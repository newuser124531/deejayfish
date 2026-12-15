// SPDX-License-Identifier: AGPL-3.0-only
// Small, opt-in Cast v2 transport. No Google account, analytics, discovery
// daemon, receiver credentials, offline cache or upstream control service.
package sfcast

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"crypto/tls"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io"
	"math"
	"net"
	"net/http"
	"strings"
	"sync"
	"time"
)

const maxMedia = 64 << 20
const maxFrame = 1 << 20
const connection = "urn:x-cast:com.google.cast.tp.connection"
const heartbeat = "urn:x-cast:com.google.cast.tp.heartbeat"
const receiver = "urn:x-cast:com.google.cast.receiver"
const media = "urn:x-cast:com.google.cast.media"
const receiverID = "receiver-0"
const senderID = "sender-opendeezer"

var invalid = errors.New("Receiver or media operation could not be verified")

// Only an explicitly specified private IPv4 address on a directly attached
// local subnet; never perform network scans, DNS, or external discovery.
func privateIP(s string) net.IP {
	ip := net.ParseIP(s)
	if ip == nil || ip.To4() == nil || !ip.IsPrivate() {
		return nil
	}
	return ip.To4()
}
func localFor(peer net.IP) (net.IP, error) {
	if peer == nil {
		return nil, invalid
	}
	xs, e := net.Interfaces()
	if e != nil {
		return nil, e
	}
	for _, x := range xs {
		if x.Flags&net.FlagUp == 0 || x.Flags&net.FlagLoopback != 0 {
			continue
		}
		as, _ := x.Addrs()
		for _, a := range as {
			n, ok := a.(*net.IPNet)
			if !ok || n.IP.To4() == nil || !n.IP.IsPrivate() || !n.Contains(peer) || n.IP.Equal(peer) {
				continue
			}
			return n.IP.To4(), nil
		}
	}
	return nil, invalid
}
func dial(address, pin string, probe bool) (*tls.Conn, string, error) {
	peer := privateIP(address)
	local, e := localFor(peer)
	if e != nil {
		return nil, "", invalid
	}
	var wanted []byte
	if !probe {
		wanted, e = hex.DecodeString(strings.ReplaceAll(strings.TrimSpace(pin), ":", ""))
		if e != nil || len(wanted) != 32 {
			return nil, "", invalid
		}
	}
	fingerprint := ""
	// A Cast device uses a self-signed TLS transport certificate. No trust on
	// first use: a separate explicit fingerprint is required for every session.
	// The probe handshake sends no Cast messages or media.
	cfg := &tls.Config{MinVersion: tls.VersionTLS12, InsecureSkipVerify: true, VerifyConnection: func(cs tls.ConnectionState) error {
		if len(cs.PeerCertificates) < 1 {
			return invalid
		}
		sum := sha256.Sum256(cs.PeerCertificates[0].Raw)
		fingerprint = hex.EncodeToString(sum[:])
		if !probe && subtle.ConstantTimeCompare(wanted, sum[:]) != 1 {
			return invalid
		}
		return nil
	}}
	d := net.Dialer{Timeout: 6 * time.Second, LocalAddr: &net.TCPAddr{IP: local}}
	c, e := tls.DialWithDialer(&d, "tcp", net.JoinHostPort(peer.String(), "8009"), cfg)
	if e != nil {
		return nil, "", invalid
	}
	return c, fingerprint, nil
}
func Probe(address string) (string, error) {
	c, p, e := dial(address, "", true)
	if c != nil {
		c.Close()
	}
	return p, e
}

// VerifyPeer checks the receiver pin without starting a Cast session.
func VerifyPeer(address, pin string) error {
	c, _, e := dial(address, pin, false)
	if c != nil {
		c.Close()
	}
	return e
}
func putString(b []byte, field byte, s string) []byte {
	b = append(b, field<<3|2)
	b = binary.AppendUvarint(b, uint64(len(s)))
	return append(b, s...)
}
func encode(dest, ns string, p map[string]interface{}) ([]byte, error) {
	data, e := json.Marshal(p)
	if e != nil {
		return nil, e
	}
	b := []byte{8, 0}
	b = putString(b, 2, senderID)
	b = putString(b, 3, dest)
	b = putString(b, 4, ns)
	b = append(b, 40, 0)
	b = putString(b, 6, string(data))
	if len(b) > maxFrame {
		return nil, invalid
	}
	return b, nil
}
func decode(b []byte) (string, string, map[string]interface{}, error) {
	var src, ns, payload string
	for len(b) > 0 {
		tag, n := binary.Uvarint(b)
		if n <= 0 {
			return "", "", nil, invalid
		}
		b = b[n:]
		switch tag & 7 {
		case 0:
			_, n = binary.Uvarint(b)
			if n <= 0 {
				return "", "", nil, invalid
			}
			b = b[n:]
		case 2:
			l, n := binary.Uvarint(b)
			if n <= 0 || l > uint64(len(b)-n) {
				return "", "", nil, invalid
			}
			b = b[n:]
			s := string(b[:int(l)])
			b = b[int(l):]
			switch tag >> 3 {
			case 2:
				src = s
			case 4:
				ns = s
			case 6:
				payload = s
			}
		default:
			return "", "", nil, invalid
		}
	}
	var p map[string]interface{}
	if src == "" || ns == "" || json.Unmarshal([]byte(payload), &p) != nil {
		return "", "", nil, invalid
	}
	return src, ns, p, nil
}
func writeFrame(w io.Writer, dest, ns string, p map[string]interface{}) error {
	b, e := encode(dest, ns, p)
	if e != nil {
		return e
	}
	var h [4]byte
	binary.BigEndian.PutUint32(h[:], uint32(len(b)))
	_, e = w.Write(append(h[:], b...))
	return e
}
func readFrame(r io.Reader) (string, string, map[string]interface{}, error) {
	var h [4]byte
	if _, e := io.ReadFull(r, h[:]); e != nil {
		return "", "", nil, e
	}
	n := binary.BigEndian.Uint32(h[:])
	if n == 0 || n > maxFrame {
		return "", "", nil, invalid
	}
	b := make([]byte, n)
	if _, e := io.ReadFull(r, b); e != nil {
		return "", "", nil, e
	}
	return decode(b)
}
func obj(v interface{}) map[string]interface{} { m, _ := v.(map[string]interface{}); return m }
func list(v interface{}) []interface{}         { a, _ := v.([]interface{}); return a }
func text(v interface{}) string                { s, _ := v.(string); return s }
func number(v interface{}) float64             { n, _ := v.(float64); return n }

type Session struct {
	conn               *tls.Conn
	peer               net.IP
	local              net.IP
	dlna               *DLNA
	transport, session string
	mediaID            float64
	finished           bool
	seq                int
	server             *http.Server
	listener           net.Listener
	endpointMu         sync.Mutex
	revoked            bool
	stopOnce           sync.Once
	expiryTimer        *time.Timer
	expiry             time.Time
}

func Open(address, pin string) (*Session, error) {
	c, _, e := dial(address, pin, false)
	if e != nil {
		return nil, e
	}
	s := &Session{conn: c, peer: privateIP(address), local: c.LocalAddr().(*net.TCPAddr).IP, expiry: time.Now().Add(2 * time.Hour)}
	if s.send(receiverID, connection, map[string]interface{}{"type": "CONNECT"}) != nil {
		s.Close()
		return nil, invalid
	}
	return s, nil
}
func (s *Session) send(dest, ns string, p map[string]interface{}) error {
	if s.conn == nil {
		return invalid
	}
	s.conn.SetWriteDeadline(time.Now().Add(5 * time.Second))
	return writeFrame(s.conn, dest, ns, p)
}
func (s *Session) request(dest, ns string, p map[string]interface{}, want string) (map[string]interface{}, error) {
	if s.conn == nil || time.Now().After(s.expiry) {
		return nil, invalid
	}
	s.seq++
	p["requestId"] = s.seq
	if e := s.send(dest, ns, p); e != nil {
		return nil, e
	}
	s.conn.SetReadDeadline(time.Now().Add(9 * time.Second))
	for i := 0; i < 100; i++ {
		src, n, r, e := readFrame(s.conn)
		if e != nil {
			return nil, e
		}
		if n == heartbeat && text(r["type"]) == "PING" {
			if s.send(src, heartbeat, map[string]interface{}{"type": "PONG"}) != nil {
				return nil, invalid
			}
			continue
		}
		if src == s.transport && n == media && text(r["type"]) == "MEDIA_STATUS" {
			s.observeCompletion(r)
		}
		if src != dest || n != ns || number(r["requestId"]) != float64(s.seq) {
			continue
		}
		if text(r["type"]) != want {
			return nil, invalid
		}
		return r, nil
	}
	return nil, invalid
}
func (s *Session) launch() error {
	r, e := s.request(receiverID, receiver, map[string]interface{}{"type": "GET_STATUS"}, "RECEIVER_STATUS")
	if e != nil {
		return e
	}
	for _, v := range list(obj(r["status"])["applications"]) {
		a := obj(v)
		if text(a["appId"]) != "E8C28D3C" || a["isIdleScreen"] != true {
			return errors.New("Receiver is busy; stop its existing session first")
		}
	}
	r, e = s.request(receiverID, receiver, map[string]interface{}{"type": "LAUNCH", "appId": "CC1AD845"}, "RECEIVER_STATUS")
	if e != nil {
		return e
	}
	for _, v := range list(obj(r["status"])["applications"]) {
		a := obj(v)
		if text(a["appId"]) == "CC1AD845" {
			s.session = text(a["sessionId"])
			s.transport = text(a["transportId"])
		}
	}
	if s.session == "" || s.transport == "" {
		return invalid
	}
	return s.send(s.transport, connection, map[string]interface{}{"type": "CONNECT"})
}

// Bounded memory only. Random bearer path, receiver-IP restriction, one
// resource, no directory browsing, no cache access, GET/HEAD with Range.
func mediaHandler(peer net.IP, path string, data []byte, mime string, until time.Time) http.Handler {
	slots := make(chan struct{}, 4)
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		host, _, e := net.SplitHostPort(r.RemoteAddr)
		if e != nil || !peer.Equal(net.ParseIP(host)) || subtle.ConstantTimeCompare([]byte(r.URL.Path), []byte(path)) != 1 || r.URL.RawQuery != "" || time.Now().After(until) || (r.Method != "GET" && r.Method != "HEAD" && r.Method != "OPTIONS") {
			http.NotFound(w, r)
			return
		}
		select {
		case slots <- struct{}{}:
			defer func() { <-slots }()
		default:
			http.Error(w, "Busy", 503)
			return
		}
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Methods", "GET, HEAD, OPTIONS")
		w.Header().Set("Access-Control-Allow-Headers", "Range")
		w.Header().Set("Access-Control-Expose-Headers", "Content-Range, Content-Length, Accept-Ranges")
		if r.Method == "OPTIONS" {
			w.WriteHeader(204)
			return
		}
		w.Header().Set("Content-Type", mime)
		w.Header().Set("X-Content-Type-Options", "nosniff")
		http.ServeContent(w, r, "audio", time.Time{}, bytes.NewReader(data))
	})
}
func (s *Session) serve(data []byte, mime string) (string, error) {
	s.endpointMu.Lock()
	defer s.endpointMu.Unlock()
	if s.revoked || time.Now().After(s.expiry) {
		return "", invalid
	}
	if len(data) == 0 || len(data) > maxMedia || (mime != "audio/mpeg" && mime != "audio/flac") {
		return "", invalid
	}
	local := s.local
	if privateIP(local.String()) == nil {
		return "", invalid
	}
	var token [32]byte
	if _, e := rand.Read(token[:]); e != nil {
		return "", e
	}
	path := "/" + hex.EncodeToString(token[:])
	l, e := net.Listen("tcp", net.JoinHostPort(local.String(), "0"))
	if e != nil {
		return "", e
	}
	s.clearMediaLocked()
	s.listener = l
	s.server = &http.Server{Handler: mediaHandler(s.peer, path, data, mime, s.expiry), ReadHeaderTimeout: 4 * time.Second, ReadTimeout: 8 * time.Second, WriteTimeout: 45 * time.Second, IdleTimeout: 10 * time.Second, MaxHeaderBytes: 8192}
	server := s.server
	go server.Serve(l)
	s.expiryTimer = time.AfterFunc(time.Until(s.expiry), func() { s.RevokeMedia() })
	return "http://" + l.Addr().String() + path, nil
}

// Caller supplies only a freshly retrieved online track, never a cache file.
func (s *Session) Load(data []byte, mime string, position float64) (map[string]interface{}, error) {
	if s.dlna == nil && s.transport == "" {
		if e := s.launch(); e != nil {
			return nil, e
		}
	}
	u, e := s.serve(data, mime)
	if e != nil {
		return nil, e
	}
	if s.dlna != nil {
		return s.dlna.load(u, position)
	}
	s.mediaID = 0
	s.finished = false
	return s.loadURL(u, mime, "BUFFERED", position)
}
func (s *Session) loadURL(url, mime, kind string, position float64) (map[string]interface{}, error) {
	r, e := s.request(s.transport, media, map[string]interface{}{"type": "LOAD", "media": map[string]interface{}{"contentId": url, "streamType": kind, "contentType": mime}, "autoplay": true, "currentTime": position}, "MEDIA_STATUS")
	if e != nil {
		return nil, e
	}
	return s.state(r)
}

// Some receivers emit the terminal status asynchronously before the next poll.
// Remember only an explicit FINISHED for the currently owned media session.
func (s *Session) observeCompletion(r map[string]interface{}) {
	if s.mediaID <= 0 {
		return
	}
	for _, v := range list(r["status"]) {
		a := obj(v)
		if number(a["mediaSessionId"]) == s.mediaID && text(a["playerState"]) == "IDLE" && text(a["idleReason"]) == "FINISHED" {
			s.finished = true
		}
	}
}
func (s *Session) state(r map[string]interface{}) (map[string]interface{}, error) {
	for _, v := range list(r["status"]) {
		a := obj(v)
		id := number(a["mediaSessionId"])
		if id <= 0 || s.mediaID != 0 && s.mediaID != id {
			continue
		}
		s.mediaID = id
		s.observeCompletion(r)
		return map[string]interface{}{"state": text(a["playerState"]), "idleReason": text(a["idleReason"]), "position": number(a["currentTime"]), "duration": number(obj(a["media"])["duration"]), "volume": number(obj(a["volume"])["level"])}, nil
	}
	if s.finished && len(list(r["status"])) == 0 {
		return map[string]interface{}{"state": "IDLE", "idleReason": "FINISHED"}, nil
	}
	return nil, invalid
}
func (s *Session) Command(action string, position float64) (map[string]interface{}, error) {
	if s.dlna != nil {
		return s.dlna.command(action, position)
	}
	if action == "VOLUME" {
		if math.IsNaN(position) || math.IsInf(position, 0) || position < 0 || position > 1 {
			return nil, invalid
		}
		_, e := s.request(receiverID, receiver, map[string]interface{}{"type": "SET_VOLUME", "volume": map[string]interface{}{"level": position}}, "RECEIVER_STATUS")
		if e != nil {
			return nil, e
		}
		return s.Command("GET_STATUS", 0)
	}
	if s.mediaID <= 0 {
		return nil, invalid
	}
	p := map[string]interface{}{"type": action, "mediaSessionId": s.mediaID}
	switch action {
	case "PLAY", "PAUSE", "GET_STATUS":
	case "SEEK":
		if math.IsNaN(position) || math.IsInf(position, 0) || position < 0 || position > 86400 {
			return nil, invalid
		}
		p["currentTime"] = position
	default:
		return nil, invalid
	}
	if e := s.send(receiverID, heartbeat, map[string]interface{}{"type": "PING"}); e != nil {
		return nil, e
	}
	r, e := s.request(s.transport, media, p, "MEDIA_STATUS")
	if e != nil {
		return nil, e
	}
	return s.state(r)
}

// Can be called concurrently with a blocked receiver operation. No new HTTP
// endpoint may be opened after revocation. TLS closure interrupts pending reads.
// Retire the current endpoint before preparing another track. Do not
// reopen after an explicit abort or session expiry.
func (s *Session) RetireTrack() error {
	s.endpointMu.Lock()
	defer s.endpointMu.Unlock()
	if s.revoked || time.Now().After(s.expiry) {
		return invalid
	}
	s.clearMediaLocked()
	return nil
}
func (s *Session) RevokeMedia() {
	s.endpointMu.Lock()
	defer s.endpointMu.Unlock()
	s.revoked = true
	s.clearMediaLocked()
}
func (s *Session) clearMediaLocked() {
	if s.expiryTimer != nil {
		s.expiryTimer.Stop()
		s.expiryTimer = nil
	}
	if s.server != nil {
		s.server.Close()
		s.server = nil
	}
	if s.listener != nil {
		s.listener.Close()
		s.listener = nil
	}
}
func (s *Session) Abort() {
	s.RevokeMedia()
	if s.conn != nil {
		s.conn.Close()
	}
	if s.dlna != nil {
		s.dlna.cancel()
	}
}
func (s *Session) Close() {
	s.stopOnce.Do(func() {
		s.RevokeMedia()
		if s.dlna != nil {
			s.dlna.close()
			return
		}
		if s.session != "" {
			_ = s.send(receiverID, receiver, map[string]interface{}{"type": "STOP", "sessionId": s.session})
		}
		if s.conn != nil {
			s.conn.Close()
		}
	})
}

// Size-limited writer for the upstream online streaming pipeline.
type Buffer struct{ buf bytes.Buffer }

func (b *Buffer) Bytes() []byte { return b.buf.Bytes() }

func (b *Buffer) Write(p []byte) (int, error) {
	if len(p) > maxMedia-b.buf.Len() {
		return 0, invalid
	}
	return b.buf.Write(p)
}

// A session's endpoint is closed by the owner on network change or timeout.
func Timeout() (context.Context, context.CancelFunc) {
	return context.WithTimeout(context.Background(), 90*time.Second)
}
