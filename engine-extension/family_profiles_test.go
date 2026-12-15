// SPDX-License-Identifier: AGPL-3.0-only
package deezer

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/http/cookiejar"
	"strings"
	"testing"
)

func sfFamilyFixture(t *testing.T, raw string) sfObject {
	t.Helper()
	var d sfObject
	if json.Unmarshal([]byte(raw), &d) != nil {
		t.Fatal("fixture")
	}
	return d
}
func TestSFFamilyPermission(t *testing.T) {
	data := sfFamilyFixture(t, `{"me":{"id":"1","family":{"main":{"id":"1","name":"Main","permissions":{"isLoggableAs":true}},"linked":[{"id":"2","name":"Linked","permissions":{"isLoggableAs":true}},{"id":"3","name":"Independent","permissions":{"isLoggableAs":false}}]}}}`)
	rows, e := sfFamilyRows(data, "1")
	if e != nil || len(rows) != 2 || rows[0]["current"] != true {
		t.Fatal("family rows")
	}
	for _, id := range []string{"1", "3", "4", "02", "0", ""} {
		if sfCanProbeProfile(rows, id) {
			t.Fatalf("unexpected permission %q", id)
		}
	}
	if !sfCanProbeProfile(rows, "2") {
		t.Fatal("linked profile rejected")
	}
	if _, e = sfFamilyRows(data, "9"); e == nil {
		t.Fatal("wrong signed-in identity")
	}
	if rows, e = sfFamilyRows(sfFamilyFixture(t, `{"me":{"id":"1","family":null}}`), "1"); e != nil || len(rows) != 0 {
		t.Fatal("no family")
	}
}
func TestSFFamilyMalformed(t *testing.T) {
	for _, raw := range []string{
		`{"me":{"id":"1","family":{"main":{"id":"1","permissions":{"isLoggableAs":true}},"linked":[{"id":"1","permissions":{"isLoggableAs":true}}]}}}`,
		`{"me":{"id":"1","family":{"main":{"id":"1","permissions":{"isLoggableAs":true}},"linked":[{"id":"2","permissions":{}}]}}}`,
		`{"me":{"id":"1","family":{"main":{"id":"1","permissions":{"isLoggableAs":true}},"linked":[{"id":"../2","permissions":{"isLoggableAs":true}}]}}}`,
	} {
		if _, e := sfFamilyRows(sfFamilyFixture(t, raw), "1"); e == nil {
			t.Fatal("malformed family accepted")
		}
	}
}

type sfFamilyTransport func(*http.Request) (*http.Response, error)

func (f sfFamilyTransport) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }
func TestSFFamilyIdentityProbe(t *testing.T) {
	for _, tc := range []struct {
		name, pipeID, gwID, accountID, jwtID string
		want, wantAccount, wantJWT           string
		calls                                int
	}{
		{"baseline match", "2", "2", "", "", "matched", "not tested", "not tested", 3},
		{"account context", "2", "1", "2", "", "different", "matched", "not tested", 4},
		{"jwt context", "2", "1", "1", "2", "different", "different", "matched", 5},
		{"persistent mismatch", "2", "1", "1", "1", "different", "different", "different", 5},
		{"unverified gateway", "2", "0", "", "", "unverified", "not tested", "not tested", 3},
		{"unverified context", "2", "1", "0", "", "different", "unverified", "not tested", 4},
		{"wrong pipe identity", "1", "2", "", "", "", "", "", 2},
	} {
		t.Run(tc.name, func(t *testing.T) {
			jar, _ := cookiejar.New(nil)
			calls := 0
			c := &http.Client{Jar: jar, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
			c.Transport = sfFamilyTransport(func(r *http.Request) (*http.Response, error) {
				calls++
				var b string
				h := make(http.Header)
				switch r.URL.String() {
				case sfFamilyAuthURL:
					raw, _ := io.ReadAll(r.Body)
					var v sfObject
					_ = json.Unmarshal(raw, &v)
					if v["account_id"] != "2" || v["arl"] != "synthetic-session" {
						t.Fatal("wrong profile request")
					}
					b = `{"jwt":"synthetic-jwt"}`
					h.Add("Set-Cookie", "sid=synthetic-sid; Domain=deezer.com; Path=/; Secure")
					h.Add("Set-Cookie", "authonly=private; Path=/; Secure")
				case sfPipeURL:
					if r.Header.Get("Authorization") != "Bearer synthetic-jwt" {
						t.Fatal("missing JWT")
					}
					b = `{"data":{"me":{"id":"` + tc.pipeID + `"}}}`
				case sfFamilyGatewayURL:
					if r.Header.Get("Authorization") != "" {
						t.Fatal("bearer forwarded to gateway")
					}
					if ck, e := r.Cookie("sid"); e != nil || ck.Value != "synthetic-sid" {
						t.Fatal("gateway attempt did not preserve original scoped cookie")
					}
					if _, e := r.Cookie("authonly"); e == nil {
						t.Fatal("auth-only cookie escaped its domain")
					}
					account, aerr := r.Cookie("account_id")
					jwt, jerr := r.Cookie("jwt")
					uid := tc.gwID
					if calls == 3 {
						if aerr == nil || jerr == nil {
							t.Fatal("baseline altered")
						}
					} else if calls == 4 {
						if aerr != nil || account.Value != "2" || jerr == nil {
							t.Fatal("wrong account context")
						}
						uid = tc.accountID
					} else if calls == 5 {
						if aerr != nil || account.Value != "2" || jerr != nil || jwt.Value != "synthetic-jwt" {
							t.Fatal("wrong JWT context")
						}
						uid = tc.jwtID
					} else {
						t.Fatal("unexpected gateway request")
					}
					b = `{"results":{"USER":{"USER_ID":"` + uid + `"},"checkForm":"synthetic-check"}}`
					h.Add("Set-Cookie", "sid=changed-by-gateway; Domain=deezer.com; Path=/; Secure")
				default:
					t.Fatal("unexpected endpoint")
				}
				return &http.Response{StatusCode: 200, Header: h, Body: io.NopCloser(strings.NewReader(b)), Request: r}, nil
			})
			got, e := sfProbeProfileIdentity(context.Background(), c, "synthetic-session", "2")
			if tc.want == "" {
				if e == nil || calls != tc.calls {
					t.Fatal("mismatched identity did not fail closed")
				}
				return
			}
			if e != nil || got["profileVerified"] != true || got["gateway"] != tc.want || got["accountContext"] != tc.wantAccount || got["jwtContext"] != tc.wantJWT || len(got) != 4 || calls != tc.calls {
				t.Fatalf("unexpected result %v, %v, calls %d", got, e, calls)
			}
		})
	}
}
