// SPDX-License-Identifier: AGPL-3.0-only
// Sailfish-specific, process-lifetime profile binding. Never switch an existing
// player/cache in place. The primary ARL is kept by the native application.
package deezer

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/cookiejar"
	"net/url"
	"strings"
	"sync"
	"time"
)

var sfProfileState struct {
	sync.RWMutex
	selected   string
	configured bool
}

// SetSailfishProfile is one-shot and is called before any client/cache opens.
// Empty means the ordinary primary-account client.
func SetSailfishProfile(id string) bool {
	sfProfileState.Lock()
	defer sfProfileState.Unlock()
	if sfProfileState.configured || (id != "" && !sfValidID(id)) {
		return false
	}
	sfProfileState.selected, sfProfileState.configured = id, true
	return true
}
func sfSelectedProfile() string {
	sfProfileState.RLock()
	defer sfProfileState.RUnlock()
	return sfProfileState.selected
}
func NewSailfish(arl string) *Client { return sfNewLinkedClient(arl, sfSelectedProfile()) }
func sfNewLinkedClient(arl, id string) *Client {
	c := New(arl)
	c.sfProfile = id
	if id != "" {
		old := c.http.CheckRedirect
		c.http.CheckRedirect = func(req *http.Request, via []*http.Request) error {
			// The verified account context must never follow redirects. Public/unsigned
			// requests may keep the upstream redirect behaviour.
			if len(via) > 0 && (via[0].URL.Hostname() == "www.deezer.com" || via[0].Header.Get("Cookie") != "" || via[0].Header.Get("Authorization") != "") {
				return http.ErrUseLastResponse
			}
			return old(req, via)
		}
	}
	return c
}

// Discover only from the credential's primary identity, even when a linked
// profile is active. Mark the current row independently of authentication.
func SailfishFamilyList(session, primary, active string) ([]sfObject, error) {
	rows, err := sfFamilyProfiles(session, primary)
	if err != nil {
		return nil, err
	}
	for _, row := range rows {
		row["current"] = sfText(row["id"]) == active
	}
	return rows, nil
}

// Never use an ID merely supplied by the UI or stored on disk. Recheck the
// primary credential's identity and service permission before activation.
func VerifySailfishLinkedProfile(session, primary, id string) bool {
	if !sfValidID(primary) || primary == id || !sfValidID(id) {
		return false
	}
	rows, err := sfFamilyProfiles(session, primary)
	if err != nil || !sfCanProbeProfile(rows, id) {
		return false
	}
	c := sfNewLinkedClient(session, id)
	return c.Login() == nil && c.UserID() == id
}

func sfLinkedAuthClient(transport http.RoundTripper) *http.Client {
	jar, _ := cookiejar.New(nil)
	return &http.Client{Jar: jar, Transport: transport, Timeout: 18 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
}

// Account-context-only route observed to match on the device. Auth + Pipe
// identity are verified each time, including gateway token renewal. Only
// cookies already scoped to the precise HTTPS gateway are copied. The JWT
// is not explicitly injected into the legacy gateway, and no preview fallback is used.
func sfLinkedGatewayHeader(ctx context.Context, transport http.RoundTripper, session, id string) (string, error) {
	client := sfLinkedAuthClient(transport)
	if _, err := sfAuthenticateLinked(ctx, client, session, id); err != nil {
		return "", err
	}
	gw, _ := url.Parse(sfFamilyGatewayURL)
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, sfFamilyGatewayURL, strings.NewReader("{}"))
	if err != nil {
		return "", sfPipeError
	}
	for _, ck := range client.Jar.Cookies(gw) {
		if ck.Name == "account_id" {
			continue
		}
		if ck.Valid() != nil {
			return "", sfPipeError
		}
		req.AddCookie(ck)
	}
	if _, err = req.Cookie("arl"); err != nil {
		return "", sfPipeError
	}
	req.AddCookie(&http.Cookie{Name: "account_id", Value: id})
	return req.Header.Get("Cookie"), nil
}
func sfReplaceSID(header, sid string) string {
	if sid == "" {
		return header
	}
	ck := &http.Cookie{Name: "sid", Value: sid}
	if ck.Valid() != nil {
		return ""
	}
	r := &http.Request{Header: make(http.Header)}
	r.Header.Set("Cookie", header)
	out := &http.Request{Header: make(http.Header)}
	for _, c := range r.Cookies() {
		if c.Name != "sid" {
			out.AddCookie(c)
		}
	}
	out.AddCookie(ck)
	return out.Header.Get("Cookie")
}

var sfProfileMismatch = errors.New("linked profile identity not verified")

// Called by the pinned client.go patch. Session fields stay atomic with the
// original login commit; on failed re-authentication, no old tokens remain.
func (c *Client) sfInvalidateProfile() {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.apiToken, c.licenseToken, c.sid, c.userID, c.userName, c.offerName, c.sfCookie = "", "", "", "", "", "", ""
	c.canHQ, c.canHiFi = false, false
}
func (c *Client) sfGatewayCredentials() (string, string) {
	c.mu.RLock()
	defer c.mu.RUnlock()
	if c.sfProfile != "" {
		return c.apiToken, c.sfCookie
	}
	ck := "arl=" + c.arl
	if c.sid != "" {
		ck += "; sid=" + c.sid
	}
	return c.apiToken, ck
}

// All account-bound Pipe operations use the same selected identity. Primary
// discovery continues through the primary credential, not the linked JWT.
func sfLinkedPipeOperation(ctx context.Context, session, expected, query string, vars sfObject, mutation bool) (sfObject, error) {
	client := sfLinkedAuthClient(nil)
	jwt, err := sfAuthenticateLinked(ctx, client, session, expected)
	if err != nil {
		return nil, err
	}
	payload := sfObject{"query": query}
	if vars != nil {
		payload["variables"] = vars
	}
	body, err := json.Marshal(payload)
	if err != nil {
		return nil, sfPipeError
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, sfPipeURL, bytes.NewReader(body))
	if err != nil {
		return nil, sfPipeError
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+jwt)
	response, _, err := sfHTTP(client, req)
	if err != nil || len(sfArray(response["errors"])) != 0 {
		return nil, sfPipeError
	}
	data := sfObj(response["data"])
	if data == nil || (!mutation && sfText(sfObj(data["me"])["id"]) != expected) {
		return nil, sfPipeError
	}
	return data, nil
}

// Conservative linked-profile rule: do not stream a track with explicit or
// unknown explicit status. This is not a complete parental-control system.
func sfNonExplicitGatewayTrack(body []byte) bool {
	var result struct {
		Results struct {
			Explicit json.RawMessage `json:"EXPLICIT_LYRICS"`
		} `json:"results"`
	}
	if json.Unmarshal(body, &result) != nil {
		return false
	}
	switch string(result.Results.Explicit) {
	case "0", `"0"`, "false":
		return true
	}
	return false
}
