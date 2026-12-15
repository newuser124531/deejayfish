package sfcast

import (
	"bytes"
	"encoding/binary"
	"net"
	"net/http/httptest"
	"testing"
	"time"
)

func TestFrame(t *testing.T) {
	var b bytes.Buffer
	if e := writeFrame(&b, "receiver-0", heartbeat, map[string]interface{}{"type": "PING"}); e != nil {
		t.Fatal(e)
	}
	src, ns, p, e := readFrame(&b)
	if e != nil || src != senderID || ns != heartbeat || p["type"] != "PING" {
		t.Fatal(src, ns, p, e)
	}
}
func TestOversize(t *testing.T) {
	var b [4]byte
	binary.BigEndian.PutUint32(b[:], maxFrame+1)
	if _, _, _, e := readFrame(bytes.NewReader(b[:])); e == nil {
		t.Fatal("accepted oversized frame")
	}
}
func TestMediaAccess(t *testing.T) {
	h := mediaHandler(net.ParseIP("192.168.1.3"), "/secret", []byte("0123456789"), "audio/mpeg", time.Now().Add(time.Minute))
	for _, x := range []struct {
		ip, path, method string
		code             int
	}{{"192.168.1.3:12", "/secret", "GET", 206}, {"192.168.1.4:12", "/secret", "GET", 404}, {"192.168.1.3:12", "/wrong", "GET", 404}, {"192.168.1.3:12", "/secret", "POST", 404}, {"192.168.1.3:12", "/secret?x=1", "GET", 404}} {
		r := httptest.NewRequest(x.method, x.path, nil)
		r.RemoteAddr = x.ip
		r.Header.Set("Range", "bytes=2-4")
		w := httptest.NewRecorder()
		h.ServeHTTP(w, r)
		if w.Code != x.code {
			t.Fatal(x, w.Code)
		}
		if x.code == 206 && w.Body.String() != "234" {
			t.Fatal(w.Body.String())
		}
	}
}
func TestExpired(t *testing.T) {
	h := mediaHandler(net.ParseIP("192.168.1.3"), "/secret", []byte("data"), "audio/mpeg", time.Now().Add(-time.Second))
	r := httptest.NewRequest("GET", "/secret", nil)
	r.RemoteAddr = "192.168.1.3:5"
	w := httptest.NewRecorder()
	h.ServeHTTP(w, r)
	if w.Code != 404 {
		t.Fatal(w.Code)
	}
}
func TestPrivate(t *testing.T) {
	for _, s := range []string{"8.8.8.8", "127.0.0.1", "169.254.1.1", "example.org", "::1"} {
		if privateIP(s) != nil {
			t.Fatal(s)
		}
	}
	if privateIP("192.168.1.1") == nil {
		t.Fatal("private")
	}
}

func TestDLNAURL(t *testing.T) {
	for _, v := range []string{"https://192.168.1.2:80/control", "http://example.org:80/control", "http://127.0.0.1:80/control", "http://192.168.1.2/control", "http://user@192.168.1.2:80/control", "http://192.168.1.2:80/control?x=y"} {
		if _, e := dlnaURL(v); e == nil {
			t.Fatal("accepted unsafe endpoint", v)
		}
	}
	if _, e := dlnaURL("http://192.168.1.2:1400/MediaRenderer/AVTransport/Control"); e != nil {
		t.Fatal(e)
	}
}
func TestDLNASOAP(t *testing.T) {
	raw := []byte(`<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body><u:GetTransportInfoResponse xmlns:u="urn:schemas-upnp-org:service:AVTransport:1"><CurrentTransportState>PLAYING</CurrentTransportState></u:GetTransportInfoResponse></s:Body></s:Envelope>`)
	r, e := parseSOAP(raw, "GetTransportInfo")
	if e != nil || r["CurrentTransportState"] != "PLAYING" {
		t.Fatal(r, e)
	}
	if _, e := parseSOAP(raw, "Play"); e == nil {
		t.Fatal("wrong action")
	}
	if _, e := parseSOAP([]byte(`<Fault/>`), "Play"); e == nil {
		t.Fatal("fault accepted")
	}
	if clock("00:03:15.5") != 195.5 || clock("10:99:01") != 0 {
		t.Fatal("clock")
	}
}
func TestQueueMediaState(t *testing.T) {
	s := &Session{}
	r, e := s.state(map[string]interface{}{"status": []interface{}{map[string]interface{}{"mediaSessionId": float64(7), "playerState": "IDLE", "idleReason": "FINISHED"}}})
	if e != nil || r["idleReason"] != "FINISHED" {
		t.Fatal(r, e)
	}
	s.mediaID = 0
	r, e = s.state(map[string]interface{}{"status": []interface{}{map[string]interface{}{"mediaSessionId": float64(8), "playerState": "PLAYING", "currentTime": float64(3)}}})
	if e != nil || s.mediaID != 8 {
		t.Fatal(r, e)
	}
}

func TestAsyncCompletion(t *testing.T) {
	s := &Session{mediaID: 7}
	s.observeCompletion(map[string]interface{}{"status": []interface{}{map[string]interface{}{"mediaSessionId": float64(8), "playerState": "IDLE", "idleReason": "FINISHED"}}})
	if s.finished {
		t.Fatal("foreign completion")
	}
	s.observeCompletion(map[string]interface{}{"status": []interface{}{map[string]interface{}{"mediaSessionId": float64(7), "playerState": "IDLE", "idleReason": "FINISHED"}}})
	r, e := s.state(map[string]interface{}{"status": []interface{}{}})
	if e != nil || r["idleReason"] != "FINISHED" {
		t.Fatal(r, e)
	}
}
