// SPDX-License-Identifier: AGPL-3.0-only
package deezer

import (
	"context"
	"net/http"
	"net/url"
	"strings"
	"time"
)

// Public editorial catalogue: no account token, cookies or custom hosts.
func sfEditorialPath(kind, id string) (string, error) {
	switch kind {
	case "editorialList":
		if id != "" {
			return "", sfPipeError
		}
		return "/editorial", nil
	case "editorialSelection", "editorialReleases":
		if id != "0" && !sfValidID(id) {
			return "", sfPipeError
		}
		suffix := "/selection"
		if kind == "editorialReleases" {
			suffix = "/releases"
		}
		return "/editorial/" + id + suffix, nil
	}
	return "", sfPipeError
}
func sfEditorialArtwork(v interface{}) string {
	s := sfSafeHTTPS(sfText(v))
	if s == "" {
		return ""
	}
	u, e := url.Parse(s)
	if e != nil {
		return ""
	}
	h := strings.ToLower(u.Hostname())
	if h == "dzcdn.net" || strings.HasSuffix(h, ".dzcdn.net") || h == "deezer.com" || strings.HasSuffix(h, ".deezer.com") {
		return s
	}
	return ""
}
func sfEditorialParse(kind string, d sfObject) (sfObject, error) {
	if d["error"] != nil {
		return nil, sfPipeError
	}
	a, ok := d["data"].([]interface{})
	if !ok {
		return nil, sfPipeError
	}
	items := []sfObject{}
	seen := map[string]bool{}
	for _, v := range a {
		n := sfObj(v)
		id := sfText(n["id"])
		if !sfValidID(id) && !(kind == "editorialList" && id == "0") || seen[id] {
			continue
		}
		name := sfText(n["name"])
		art := sfEditorialArtwork(n["picture_medium"])
		row := sfObject{"id": id, "name": name, "artworkUrl": art}
		if kind != "editorialList" {
			row["name"] = sfText(n["title"])
			row["artworkUrl"] = sfEditorialArtwork(n["cover_medium"])
			artist := sfObj(n["artist"])
			row["artistId"] = sfText(artist["id"])
			row["artistLine"] = sfText(artist["name"])
		}
		if sfText(row["name"]) == "" {
			continue
		}
		seen[id] = true
		items = append(items, row)
		if len(items) >= 100 {
			break
		}
	}
	if kind == "editorialList" {
		return sfObject{"items": items}, nil
	}
	return sfObject{"albums": items}, nil
}
func sfEditorial(kind, id string) (sfObject, error) {
	path, e := sfEditorialPath(kind, id)
	if e != nil {
		return nil, e
	}
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	u := url.URL{Scheme: "https", Host: "api.deezer.com", Path: path, RawQuery: "limit=100"}
	req, e := http.NewRequestWithContext(ctx, "GET", u.String(), nil)
	if e != nil {
		return nil, e
	}
	c := &http.Client{Timeout: 15 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return sfPipeError }, Transport: &http.Transport{Proxy: nil}}
	d, _, e := sfHTTP(c, req)
	if e != nil {
		return nil, e
	}
	return sfEditorialParse(kind, d)
}
