// SPDX-License-Identifier: AGPL-3.0-only
package sfcast

// Explicit, manually configured local AVTransport v1 receiver. No SSDP scan,
// credentials, DNS, redirects, proxies or automatic device trust.
import (
	"bytes"
	"context"
	"encoding/xml"
	"fmt"
	"io"
	"math"
	"net"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"
)

const avTransport = "urn:schemas-upnp-org:service:AVTransport:1"

type DLNA struct {
	target    string
	client    *http.Client
	ctx       context.Context
	cancel    context.CancelFunc
	started   bool
	lastState string
}

func dlnaURL(address string) (*url.URL, error) {
	u, e := url.Parse(address)
	if e != nil || u.Scheme != "http" || u.User != nil || u.RawQuery != "" || u.Fragment != "" || u.Path == "" || u.Opaque != "" || privateIP(u.Hostname()) == nil {
		return nil, invalid
	}
	port, e := strconv.Atoi(u.Port())
	if e != nil || port < 1 || port > 65535 {
		return nil, invalid
	}
	return u, nil
}
func OpenDLNA(address string) (*Session, error) {
	u, e := dlnaURL(address)
	if e != nil {
		return nil, e
	}
	peer := privateIP(u.Hostname())
	local, e := localFor(peer)
	if e != nil {
		return nil, e
	}
	dialer := &net.Dialer{Timeout: 5 * time.Second, LocalAddr: &net.TCPAddr{IP: local}}
	tr := &http.Transport{Proxy: nil, DisableKeepAlives: true, DialContext: func(ctx context.Context, network, addr string) (net.Conn, error) {
		if addr != u.Host {
			return nil, invalid
		}
		return dialer.DialContext(ctx, network, addr)
	}}
	ctx, cancel := context.WithCancel(context.Background())
	d := &DLNA{target: u.String(), client: &http.Client{Transport: tr, Timeout: 8 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return invalid }}, ctx: ctx, cancel: cancel}
	r, e := d.soap("GetTransportInfo", nil)
	if e != nil || (r["CurrentTransportState"] != "STOPPED" && r["CurrentTransportState"] != "NO_MEDIA_PRESENT") {
		cancel()
		return nil, invalid
	}
	return &Session{peer: peer, local: local, dlna: d, expiry: time.Now().Add(2 * time.Hour)}, nil
}
func esc(s string) string { var b bytes.Buffer; _ = xml.EscapeText(&b, []byte(s)); return b.String() }
func (d *DLNA) soap(action string, args [][2]string) (map[string]string, error) {
	var b strings.Builder
	fmt.Fprintf(&b, `<?xml version="1.0"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body><u:%s xmlns:u="%s"><InstanceID>0</InstanceID>`, action, avTransport)
	for _, p := range args {
		fmt.Fprintf(&b, "<%s>%s</%s>", p[0], esc(p[1]), p[0])
	}
	fmt.Fprintf(&b, "</u:%s></s:Body></s:Envelope>", action)
	req, e := http.NewRequestWithContext(d.ctx, "POST", d.target, strings.NewReader(b.String()))
	if e != nil {
		return nil, e
	}
	req.Header.Set("Content-Type", `text/xml; charset="utf-8"`)
	req.Header.Set("SOAPACTION", `"`+avTransport+`#`+action+`"`)
	resp, e := d.client.Do(req)
	if e != nil {
		return nil, e
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return nil, invalid
	}
	raw, e := io.ReadAll(io.LimitReader(resp.Body, 65537))
	if e != nil || len(raw) > 65536 {
		return nil, invalid
	}
	return parseSOAP(raw, action)
}
func parseSOAP(raw []byte, action string) (map[string]string, error) {
	p := xml.NewDecoder(bytes.NewReader(raw))
	found := false
	out := map[string]string{}
	for {
		t, e := p.Token()
		if e == io.EOF {
			break
		}
		if e != nil {
			return nil, invalid
		}
		if a, ok := t.(xml.StartElement); ok {
			if a.Name.Local == "Fault" {
				return nil, invalid
			}
			if a.Name.Local == action+"Response" && a.Name.Space == avTransport {
				found = true
				for {
					v, e := p.Token()
					if e != nil {
						return nil, invalid
					}
					if end, ok := v.(xml.EndElement); ok && end.Name == a.Name {
						break
					}
					if el, ok := v.(xml.StartElement); ok {
						var s string
						if p.DecodeElement(&s, &el) != nil {
							return nil, invalid
						}
						out[el.Name.Local] = s
					}
				}
			}
		}
	}
	if !found {
		return nil, invalid
	}
	return out, nil
}
func (d *DLNA) load(u string, position float64) (map[string]interface{}, error) {
	if _, e := d.soap("SetAVTransportURI", [][2]string{{"CurrentURI", u}, {"CurrentURIMetaData", ""}}); e != nil {
		return nil, e
	}
	d.started = true
	if _, e := d.soap("Play", [][2]string{{"Speed", "1"}}); e != nil {
		return nil, e
	}
	d.lastState = "PLAYING"
	if position > 0 {
		return d.command("SEEK", position)
	}
	return d.command("GET_STATUS", 0)
}
func clock(s string) float64 {
	a := strings.Split(s, ":")
	if len(a) != 3 {
		return 0
	}
	h, e := strconv.Atoi(a[0])
	m, f := strconv.Atoi(a[1])
	n, g := strconv.ParseFloat(a[2], 64)
	if e != nil || f != nil || g != nil || h < 0 || h > 24 || m < 0 || m > 59 || math.IsNaN(n) || n < 0 || n >= 60 {
		return 0
	}
	return float64(h*3600+m*60) + n
}
func (d *DLNA) command(action string, position float64) (map[string]interface{}, error) {
	var e error
	switch action {
	case "PLAY":
		_, e = d.soap("Play", [][2]string{{"Speed", "1"}})
	case "PAUSE":
		_, e = d.soap("Pause", nil)
	case "SEEK":
		if position < 0 || position > 86400 {
			return nil, invalid
		}
		n := int(position)
		_, e = d.soap("Seek", [][2]string{{"Unit", "REL_TIME"}, {"Target", fmt.Sprintf("%02d:%02d:%02d", n/3600, n/60%60, n%60)}})
	case "GET_STATUS":
	default:
		return nil, invalid
	}
	if e != nil {
		return nil, e
	}
	r, e := d.soap("GetTransportInfo", nil)
	if e != nil {
		return nil, e
	}
	state := r["CurrentTransportState"]
	p, e := d.soap("GetPositionInfo", nil)
	if e != nil {
		return nil, e
	}
	v := clock(p["RelTime"])
	duration := clock(p["TrackDuration"])
	idle := ""
	if state == "STOPPED" || state == "NO_MEDIA_PRESENT" {
		if d.lastState == "PLAYING" && duration > 0 && v >= duration-2 {
			idle = "FINISHED"
		}
		state = "IDLE"
	}
	if state == "PAUSED_PLAYBACK" {
		state = "PAUSED"
	}
	if state == "TRANSITIONING" {
		state = "BUFFERING"
	}
	d.lastState = state
	return map[string]interface{}{"state": state, "idleReason": idle, "position": v, "duration": duration}, nil
}
func (d *DLNA) close() {
	if d.started && d.ctx.Err() == nil {
		_, _ = d.soap("Stop", nil)
	}
	d.cancel()
	d.client.CloseIdleConnections()
}
