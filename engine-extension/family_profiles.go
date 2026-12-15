// SPDX-License-Identifier: AGPL-3.0-only
// Family discovery and isolated authentication of linked profiles.
package deezer

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/cookiejar"
	"net/url"
	"strings"
	"time"
)

const sfFamilyQuery = `query{me{id family{main{id name permissions{isLoggableAs}} linked{id name permissions{isLoggableAs}}}}}`
const sfFamilyAuthURL = "https://auth.deezer.com/login/arl?jo=p&rto=c&i=p"
const sfFamilyGatewayURL = "https://www.deezer.com/ajax/gw-light.php?method=deezer.getUserData&input=3&api_version=1.0&api_token="

func sfFamilyRows(data sfObject, expected string) ([]sfObject, error) {
	me := sfObj(data["me"])
	if !sfValidID(expected) || sfText(me["id"]) != expected {
		return nil, sfPipeError
	}
	out := make([]sfObject, 0)
	familyValue, present := me["family"]
	if !present {
		return nil, sfPipeError
	}
	if familyValue == nil {
		return out, nil
	}
	family := sfObj(me["family"])
	if family == nil {
		return nil, sfPipeError
	}
	linked, ok := family["linked"].([]interface{})
	if !ok || len(linked) > 30 {
		return nil, sfPipeError
	}
	main := sfObj(family["main"])
	if main == nil {
		return nil, sfPipeError
	}
	seen := map[string]bool{}
	add := func(row sfObject, primary bool) bool {
		id, name := sfText(row["id"]), sfText(row["name"])
		allowed, ok := sfObj(row["permissions"])["isLoggableAs"].(bool)
		if !sfValidID(id) || len(name) > 512 || seen[id] || !ok {
			return false
		}
		seen[id] = true
		if name == "" {
			name = "Deezer profile"
		}
		// Only the signed-in profile and profiles explicitly loggable using it.
		if id == expected || (!primary && allowed && sfText(main["id"]) == expected) {
			out = append(out, sfObject{"id": id, "name": name, "current": id == expected, "primary": primary, "linkedLogin": !primary && allowed && id != expected})
		}
		return true
	}
	if !add(main, true) {
		return nil, sfPipeError
	}
	for _, item := range linked {
		if !add(sfObj(item), false) {
			return nil, sfPipeError
		}
	}
	return out, nil
}

func sfFamilyProfiles(session, expected string) ([]sfObject, error) {
	data, e := sfPrimaryPipeOperation(context.Background(), session, expected, sfFamilyQuery, nil, false)
	if e != nil {
		return nil, e
	}
	return sfFamilyRows(data, expected)
}

func sfCanProbeProfile(rows []sfObject, id string) bool {
	if !sfValidID(id) {
		return false
	}
	for _, row := range rows {
		if sfText(row["id"]) == id && row["linkedLogin"] == true {
			return true
		}
	}
	return false
}

func sfProbeProfile(session, expected, id string) (sfObject, error) {
	// Never accept a caller-supplied account ID without a fresh, verified
	// Family permission response from the currently signed-in account.
	rows, e := sfFamilyProfiles(session, expected)
	if e != nil || !sfCanProbeProfile(rows, id) {
		return nil, sfPipeError
	}
	ctx, cancel := context.WithTimeout(context.Background(), 50*time.Second)
	defer cancel()
	jar, e := cookiejar.New(nil)
	if e != nil {
		return nil, sfPipeError
	}
	client := &http.Client{Jar: jar, Timeout: 12 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	return sfProbeProfileIdentity(ctx, client, session, id)
}

// Identity probe uses a fresh client with its own jar and no redirects.
// Its transport can be replaced by a deterministic test fixture.
func sfProbeProfileIdentity(ctx context.Context, client *http.Client, session, id string) (sfObject, error) {
	jwt, e := sfAuthenticateLinked(ctx, client, session, id)
	if e != nil {
		return nil, e
	}
	// Reproduce the existing gateway check, then (only on a verified mismatch)
	// test explicit profile context. Each attempt gets a fresh isolated jar;
	// a gateway response cannot replace the cookies used by the next attempt.
	// account_id and jwt are observed web cookie names, not a documented API.
	// No playback, mutation, persistence or fallback to the primary account.
	status := sfFamilyGatewayProbe(ctx, client, id, nil)
	account, withJWT := "not tested", "not tested"
	if status == "different" {
		account = sfFamilyGatewayProbe(ctx, client, id, []*http.Cookie{{Name: "account_id", Value: id, Path: "/", Secure: true, HttpOnly: true}})
		if account == "different" {
			jwtCookie := &http.Cookie{Name: "jwt", Value: jwt, Path: "/", Secure: true, HttpOnly: true}
			if len(jwt) <= 4096 && jwtCookie.Valid() == nil {
				withJWT = sfFamilyGatewayProbe(ctx, client, id, []*http.Cookie{{Name: "account_id", Value: id, Path: "/", Secure: true, HttpOnly: true}, jwtCookie})
			}
		}
	}
	return sfObject{"profileVerified": true, "gateway": status, "accountContext": account, "jwtContext": withJWT}, nil
}

// The same isolated ARL + account_id authentication that the device probe verified.
func sfAuthenticateLinked(ctx context.Context, client *http.Client, session, id string) (string, error) {
	if !sfValidID(id) || len(session) == 0 || len(session) > 4096 || strings.ContainsAny(session, "\r\n;") || client.Jar == nil {
		return "", sfPipeError
	}
	// Keep cookies isolated and respect domain/path. Never return credentials.
	authURL, _ := url.Parse(sfFamilyAuthURL)
	client.Jar.SetCookies(authURL, []*http.Cookie{{Name: "arl", Value: session, Domain: "deezer.com", Path: "/", Secure: true}})
	body, _ := json.Marshal(sfObject{"arl": session, "account_id": id})
	req, e := http.NewRequestWithContext(ctx, "POST", sfFamilyAuthURL, bytes.NewReader(body))
	if e != nil {
		return "", sfPipeError
	}
	req.Header.Set("Content-Type", "application/json")
	auth, _, e := sfHTTP(client, req)
	if e != nil {
		return "", sfPipeError
	}
	jwt := sfText(auth["jwt"])
	if jwt == "" || len(jwt) > 16384 || strings.ContainsAny(jwt, "\r\n") {
		return "", sfPipeError
	}
	req, e = http.NewRequestWithContext(ctx, "POST", sfPipeURL, strings.NewReader(`{"query":"query{me{id}}"}`))
	if e != nil {
		return "", sfPipeError
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+jwt)
	result, _, e := sfHTTP(client, req)
	if e != nil || len(sfArray(result["errors"])) != 0 || sfText(sfObj(sfObj(result["data"])["me"])["id"]) != id {
		return "", sfPipeError
	}
	return jwt, nil
}

func sfFamilyGatewayProbe(ctx context.Context, source *http.Client, id string, extra []*http.Cookie) string {
	gwURL, err := url.Parse(sfFamilyGatewayURL)
	if err != nil || source.Jar == nil {
		return "unverified"
	}
	jar, err := cookiejar.New(nil)
	if err != nil {
		return "unverified"
	}
	// Copy only cookies already scoped to this precise HTTPS endpoint.
	// The new explicit cookies are host-only; never forward to another host.
	replaced := map[string]bool{}
	for _, c := range extra {
		replaced[c.Name] = true
	}
	for _, c := range source.Jar.Cookies(gwURL) {
		if replaced[c.Name] {
			continue
		}
		jar.SetCookies(gwURL, []*http.Cookie{{Name: c.Name, Value: c.Value, Path: "/ajax", Secure: true, HttpOnly: true}})
	}
	jar.SetCookies(gwURL, extra)
	client := &http.Client{Jar: jar, Transport: source.Transport, Timeout: source.Timeout, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	req, e := http.NewRequestWithContext(ctx, "POST", sfFamilyGatewayURL, strings.NewReader("{}"))
	if e != nil {
		return "unverified"
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("User-Agent", userAgent)
	gw, _, e := sfHTTP(client, req)
	if e != nil {
		return "unverified"
	}
	r := sfObj(gw["results"])
	uid := sfText(sfObj(r["USER"])["USER_ID"])
	if !sfValidID(uid) || sfText(r["checkForm"]) == "" {
		return "unverified"
	}
	if uid == id {
		return "matched"
	}
	return "different"
}
