// SPDX-License-Identifier: AGPL-3.0-only
package deezer

import (
	"encoding/json"
	"io"
	"net/http"
	"strings"
	"testing"
)

// Exercises the real patched OpenDeezer Login/gw code, not a stand-in client.
func TestSFLinkedClientLoginAndRenewal(t *testing.T) {
	c := sfNewLinkedClient("fixture-arl", "2")
	gatewayID, pipeID := "2", "2"
	loginCount, requestCount := 0, 0
	rotate := false
	c.http.Transport = sfFamilyTransport(func(req *http.Request) (*http.Response, error) {
		h := make(http.Header)
		var body string
		switch req.URL.String() {
		case sfFamilyAuthURL:
			var v sfObject
			_ = json.NewDecoder(req.Body).Decode(&v)
			if v["arl"] != "fixture-arl" || v["account_id"] != "2" {
				t.Fatal("wrong linked auth context")
			}
			h.Add("Set-Cookie", "sid=auth-sid; Domain=deezer.com; Path=/; Secure")
			h.Add("Set-Cookie", "auth-only=private; Path=/; Secure")
			body = `{"jwt":"fixture-jwt"}`
		case sfPipeURL:
			if req.Header.Get("Authorization") != "Bearer fixture-jwt" {
				t.Fatal("missing linked JWT")
			}
			body = `{"data":{"me":{"id":"` + pipeID + `"}}}`
		default:
			if req.URL.Hostname() != "www.deezer.com" {
				t.Fatal("unexpected host")
			}
			if v, e := req.Cookie("account_id"); e != nil || v.Value != "2" {
				t.Fatal("missing account context")
			}
			if _, e := req.Cookie("auth-only"); e == nil {
				t.Fatal("auth-host cookie escaped")
			}
			if _, e := req.Cookie("jwt"); e == nil || req.Header.Get("Authorization") != "" {
				t.Fatal("JWT forwarded")
			}
			if req.URL.Query().Get("method") == "deezer.getUserData" {
				loginCount++
				if v, e := req.Cookie("sid"); e != nil || v.Value != "auth-sid" {
					t.Fatal("auth SID not retained")
				}
				h.Add("Set-Cookie", "sid=gateway-sid; Path=/; Secure")
				body = `{"results":{"checkForm":"fixture-token","USER":{"USER_ID":"` + gatewayID + `","BLOG_NAME":"Linked","OPTIONS":{"license_token":"fixture-licence","web_hq":true}}}}`
			} else {
				requestCount++
				if v, e := req.Cookie("sid"); e != nil || v.Value != "gateway-sid" {
					t.Fatal("gateway SID missing")
				}
				if req.URL.Query().Get("api_token") != "fixture-token" {
					t.Fatal("wrong API token")
				}
				if rotate {
					rotate = false
					body = `{"error":{"TOKEN":"expired"}}`
				} else {
					body = `{"results":{"ok":true}}`
				}
			}
		}
		return &http.Response{StatusCode: 200, Header: h, Body: io.NopCloser(strings.NewReader(body)), Request: req}, nil
	})
	if e := c.Login(); e != nil || c.UserID() != "2" || !c.Account().Premium {
		t.Fatalf("linked login: %v", e)
	}
	rotate = true
	if _, e := c.gw("playlist.getSongs", "{}"); e != nil || loginCount != 2 || requestCount != 2 {
		t.Fatalf("renewal: %v (%d,%d)", e, loginCount, requestCount)
	}
	gatewayID = "1"
	if e := c.Login(); e == nil || c.LoggedIn() || c.UserID() != "" {
		t.Fatal("different gateway identity not rejected")
	}
	if _, e := c.gwRaw("playlist.getSongs", "{}"); e == nil {
		t.Fatal("stale token survived mismatch")
	}
	gatewayID = "2"
	pipeID = "1"
	if e := c.Login(); e == nil || c.LoggedIn() || loginCount != 3 {
		t.Fatal("wrong Pipe identity reached gateway")
	}
}

func TestSFLinkedExplicitPolicy(t *testing.T) {
	for _, tc := range []struct {
		value string
		ok    bool
	}{{`0`, true}, {`"0"`, true}, {`false`, true}, {`1`, false}, {`"1"`, false}, {`true`, false}, {`null`, false}, {`"unknown"`, false}} {
		if got := sfNonExplicitGatewayTrack([]byte(`{"results":{"EXPLICIT_LYRICS":` + tc.value + `}}`)); got != tc.ok {
			t.Fatal(tc.value, got)
		}
	}
	for _, v := range []string{`{"results":{}}`, `{`, `{"results":{"EXPLICIT_LYRICS":""}}`} {
		if sfNonExplicitGatewayTrack([]byte(v)) {
			t.Fatal("unknown classification accepted")
		}
	}
}

func TestSFIndependentFamilyCannotSwitch(t *testing.T) {
	data := sfFamilyFixture(t, `{"me":{"id":"3","family":{"main":{"id":"1","permissions":{"isLoggableAs":false}},"linked":[{"id":"2","permissions":{"isLoggableAs":true}},{"id":"3","permissions":{"isLoggableAs":false}}]}}}`)
	rows, e := sfFamilyRows(data, "3")
	if e != nil || len(rows) != 1 || rows[0]["id"] != "3" || sfCanProbeProfile(rows, "2") {
		t.Fatal("independent profile can switch to other family member")
	}
}
