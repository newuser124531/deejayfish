// SPDX-License-Identifier: AGPL-3.0-only
// Narrow, read-only Deezer Pipe integration. No third-party service or SDK.
// API shape checked against music-assistant/deezer-python-gql (Apache-2.0).
package deezer

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"net"
	"net/http"
	"net/url"
	"strings"
	"time"
)

const sfAuthURL = "https://auth.deezer.com/login/arl?jo=p&rto=c&i=c"
const sfPipeURL = "https://pipe.deezer.com/api"
const sfMaxResponse = 2 * 1024 * 1024

var sfPipeError = errors.New("Deezer information service unavailable")

type sfObject = map[string]interface{}

func sfObj(v interface{}) sfObject        { o, _ := v.(map[string]interface{}); return o }
func sfArray(v interface{}) []interface{} { a, _ := v.([]interface{}); return a }
func sfText(v interface{}) string {
	switch x := v.(type) {
	case string:
		return x
	case json.Number:
		return string(x)
	}
	return ""
}
func sfSafeHTTPS(v string) string {
	u, e := url.Parse(v)
	if e != nil || u.Scheme != "https" || u.User != nil || u.Hostname() == "" || !strings.Contains(u.Hostname(), ".") || net.ParseIP(u.Hostname()) != nil || (u.Port() != "" && u.Port() != "443") {
		return ""
	}
	h := strings.ToLower(u.Hostname())
	if strings.HasSuffix(h, ".local") || strings.HasSuffix(h, ".localhost") || strings.HasSuffix(h, ".internal") {
		return ""
	}
	return v
}

// A conservative initial DNS check. Native multimedia resolves independently,
// so this is not a complete redirect/rebinding security boundary.
func sfPublicRadioIP(ip net.IP) bool {
	if ip == nil || !ip.IsGlobalUnicast() || ip.IsPrivate() || ip.IsLoopback() || ip.IsLinkLocalUnicast() {
		return false
	}
	if v := ip.To4(); v != nil {
		return !(v[0] == 0 || v[0] >= 224 || (v[0] == 100 && v[1] >= 64 && v[1] <= 127) || (v[0] == 192 && v[1] == 0) || (v[0] == 192 && v[1] == 88 && v[2] == 99) || (v[0] == 198 && (v[1] == 18 || v[1] == 19 || (v[1] == 51 && v[2] == 100))) || (v[0] == 203 && v[1] == 0 && v[2] == 113))
	}
	// Permit global IPv6 unicast only, excluding documentation, Teredo and 6to4.
	v := ip.To16()
	return v != nil && v[0]&0xe0 == 0x20 && !(v[0] == 0x20 && v[1] == 0x01 && (v[2] == 0 || (v[2] == 0x0d && v[3] == 0xb8))) && !(v[0] == 0x20 && v[1] == 0x02)
}
func sfRadioURL(v string) string {
	if sfSafeHTTPS(v) == "" {
		return ""
	}
	u, _ := url.Parse(v)
	ctx, cancel := context.WithTimeout(context.Background(), 4*time.Second)
	defer cancel()
	ips, err := net.DefaultResolver.LookupIPAddr(ctx, u.Hostname())
	if err != nil || len(ips) == 0 || len(ips) > 64 {
		return ""
	}
	for _, a := range ips {
		if a.Zone != "" || !sfPublicRadioIP(a.IP) {
			return ""
		}
	}
	return v
}
func sfCover(v interface{}) string {
	for _, x := range sfArray(sfObj(v)["urls"]) {
		s := sfSafeHTTPS(sfText(x))
		if s != "" {
			u, _ := url.Parse(s)
			h := strings.ToLower(u.Hostname())
			if h == "dzcdn.net" || strings.HasSuffix(h, ".dzcdn.net") || h == "deezer.com" || strings.HasSuffix(h, ".deezer.com") {
				return s
			}
		}
	}
	return ""
}
func sfEdges(v interface{}) []sfObject {
	out := []sfObject{}
	for _, x := range sfArray(sfObj(v)["edges"]) {
		n := sfObj(sfObj(x)["node"])
		if n != nil {
			out = append(out, n)
		}
	}
	return out
}
func sfHTTP(client *http.Client, req *http.Request) (sfObject, []*http.Cookie, error) {
	r, e := client.Do(req)
	if e != nil {
		return nil, nil, sfPipeError
	}
	defer r.Body.Close()
	if r.StatusCode != 200 {
		return nil, nil, sfPipeError
	}
	b, e := io.ReadAll(io.LimitReader(r.Body, sfMaxResponse+1))
	if e != nil || len(b) > sfMaxResponse {
		return nil, nil, sfPipeError
	}
	var result sfObject
	d := json.NewDecoder(bytes.NewReader(b))
	d.UseNumber()
	if d.Decode(&result) != nil {
		return nil, nil, sfPipeError
	}
	return result, r.Cookies(), nil
}
func sfPipeQuery(session, expected, query, arg string) (sfObject, error) {
	var vars sfObject
	if strings.Contains(query, "$id") {
		vars = sfObject{"id": arg}
	}
	return sfPipeQueryVars(context.Background(), session, expected, query, vars)
}
func sfPipeQueryVars(ctx context.Context, session, expected, query string, vars sfObject) (sfObject, error) {
	return sfPipeOperation(ctx, session, expected, query, vars, false)
}
func sfPipeMutation(session, expected, query string, vars sfObject) (sfObject, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 45*time.Second)
	defer cancel()
	return sfPipeOperation(ctx, session, expected, query, vars, true)
}
func sfPipeOperation(ctx context.Context, session, expected, query string, vars sfObject, mutation bool) (sfObject, error) {
	if !sfValidID(expected) || len(session) == 0 || len(session) > 4096 || strings.ContainsAny(session, "\r\n;") {
		return nil, sfPipeError
	}
	if selected := sfSelectedProfile(); selected != "" {
		if selected != expected {
			return nil, sfPipeError
		}
		return sfLinkedPipeOperation(ctx, session, expected, query, vars, mutation)
	}
	return sfPrimaryPipeOperation(ctx, session, expected, query, vars, mutation)
}

// The only primary-context call allowed while linked is the read-only Family
// discovery request. No general operation may silently fall back to primary.
func sfPrimaryPipeOperation(ctx context.Context, session, expected, query string, vars sfObject, mutation bool) (sfObject, error) {
	if !sfValidID(expected) || len(session) == 0 || len(session) > 4096 || strings.ContainsAny(session, "\r\n;") {
		return nil, sfPipeError
	}
	if sfSelectedProfile() != "" && (mutation || query != sfFamilyQuery) {
		return nil, sfPipeError
	}
	client := &http.Client{Timeout: 18 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	req, e := http.NewRequestWithContext(ctx, "POST", sfAuthURL, nil)
	if e != nil {
		return nil, sfPipeError
	}
	req.AddCookie(&http.Cookie{Name: "arl", Value: session})
	auth, cookies, e := sfHTTP(client, req)
	if e != nil {
		return nil, e
	}
	jwt := sfText(auth["jwt"])
	if jwt == "" || len(jwt) > 16384 || strings.ContainsAny(jwt, "\r\n") {
		return nil, sfPipeError
	}
	// Use the same authenticated client for identity preflight and mutation.
	send := func(q string, v sfObject) (sfObject, error) {
		payload := sfObject{"query": q}
		if v != nil {
			payload["variables"] = v
		}
		body, _ := json.Marshal(payload)
		req, e := http.NewRequestWithContext(ctx, "POST", sfPipeURL, bytes.NewReader(body))
		if e != nil {
			return nil, sfPipeError
		}
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("Authorization", "Bearer "+jwt)
		for _, cookie := range cookies {
			if !strings.EqualFold(cookie.Name, "arl") {
				req.AddCookie(&http.Cookie{Name: cookie.Name, Value: cookie.Value})
			}
		}
		resp, _, e := sfHTTP(client, req)
		if e != nil {
			return nil, e
		}
		if mutation && len(sfArray(resp["errors"])) != 0 {
			return nil, sfPipeError
		}
		return sfObj(resp["data"]), nil
	}
	if mutation {
		identity, e := send(`query{me{id}}`, nil)
		if e != nil || sfText(sfObj(identity["me"])["id"]) != expected {
			return nil, sfPipeError
		}
		return send(query, vars)
	}
	data, e := send(query, vars)
	if e != nil || sfText(sfObj(data["me"])["id"]) != expected {
		return nil, sfPipeError
	}
	return data, nil
}
func sfStationID(id string) bool {
	if len(id) == 0 || len(id) > 128 {
		return false
	}
	for _, r := range id {
		if !strings.ContainsRune("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.:=+-", r) {
			return false
		}
	}
	return true
}
func sfStation(n sfObject) sfObject {
	id, name := sfText(n["id"]), sfText(n["name"])
	if !sfStationID(id) || name == "" {
		return nil
	}
	return sfObject{"id": id, "name": name, "artworkUrl": sfCover(n["cover"]), "description": sfText(n["description"]), "country": sfText(n["country"])}
}
func sfRecommended(n sfObject, kind string) sfObject {
	id := sfText(n["id"])
	if !sfValidID(id) {
		return nil
	}
	name := sfText(n["name"])
	if kind == "album" {
		name = sfText(n["displayTitle"])
	} else if kind == "playlist" {
		name = sfText(n["title"])
	}
	if name == "" {
		return nil
	}
	out := sfObject{"id": id, "name": name}
	if kind == "album" {
		out["artworkUrl"] = sfCover(n["cover"])
		for _, a := range sfEdges(n["contributors"]) {
			out["artistId"] = sfText(a["id"])
			out["artistName"] = sfText(a["name"])
			break
		}
	} else {
		out["artworkUrl"] = sfCover(n["picture"])
	}
	return out
}

// All operations have fixed query text; user input is a GraphQL variable.
func SailfishPipe(session, expected, kind, arg string) (sfObject, error) {
	if kind == "familyProfiles" {
		rows, e := sfFamilyProfiles(session, expected)
		if e != nil {
			return nil, e
		}
		return sfObject{"items": rows}, nil
	}
	if kind == "familyProfileCheck" {
		return sfProbeProfile(session, expected, arg)
	}
	switch kind {
	case "editorialList", "editorialSelection", "editorialReleases":
		return sfEditorial(kind, arg)
	case "flowConfigs", "madeForMe", "flowConfig", "smartTracklist", "syncedLyrics", "playlistDetails", "artistTours", "albumCredits":
		return sfNextRead(session, expected, kind, arg)
	case "favoritePodcasts":
		return sfFavoritePodcasts(session, expected)
	case "playlistMove", "playlistUpdate":
		return sfNextPlaylistEdit(session, expected, kind, arg)
	}
	if kind == "favoriteDates" {
		return sfFavoriteDates(session, expected, arg)
	}
	var query string
	switch kind {
	case "artistInfo":
		query = `query($id:String!){me{id} artist(artistId:$id){id name fansCount bio{full}}}`
	case "albumInfo":
		query = `query($id:String!){me{id} album(albumId:$id){id displayTitle releaseDate label copyright type tracksCount discsCount isExplicit contributors(first:5,roles:[MAIN]){edges{node{... on Artist{id name}}}}}}`
	case "radioSearch":
		query = `query($id:String!){me{id} search(query:$id){results{livestreams(first:30){edges{node{id name cover{urls(pictureRequest:{width:300,height:300})}}}}}}}`
	case "radioStream":
		query = `query($id:String!){me{id} livestream(livestreamId:$id){id name description country cover{urls(pictureRequest:{width:300,height:300})} media{url codec{type bitrate}}}}`
	case "discover":
		query = `query{me{id recommendations{playlists(first:15){edges{node{id title picture{urls(pictureRequest:{width:300,height:300})}}}} newReleases(first:15){edges{node{id displayTitle cover{urls(pictureRequest:{width:300,height:300})} contributors(first:3,roles:[MAIN]){edges{node{... on Artist{id name}}}}}}} artists(first:15){edges{node{id name picture{urls(pictureRequest:{width:300,height:300})}}}}}}}`
	default:
		return nil, sfPipeError
	}
	if kind == "radioSearch" {
		if len(strings.TrimSpace(arg)) < 2 || len(arg) > 512 {
			return nil, sfPipeError
		}
	} else if kind == "radioStream" {
		if !sfStationID(arg) {
			return nil, sfPipeError
		}
	} else if kind != "discover" && !sfValidID(arg) {
		return nil, sfPipeError
	}
	d, e := sfPipeQuery(session, expected, query, arg)
	if e != nil {
		return nil, e
	}
	switch kind {
	case "artistInfo":
		n := sfObj(d["artist"])
		if sfText(n["id"]) != arg || sfText(n["name"]) == "" {
			return nil, sfPipeError
		}
		return sfObject{"name": n["name"], "fans": n["fansCount"], "biography": sfText(sfObj(n["bio"])["full"])}, nil
	case "albumInfo":
		n := sfObj(d["album"])
		if sfText(n["id"]) != arg || sfText(n["displayTitle"]) == "" {
			return nil, sfPipeError
		}
		a := []string{}
		artistID := ""
		for _, v := range sfEdges(n["contributors"]) {
			if artistID == "" {
				artistID = sfText(v["id"])
			}
			if name := sfText(v["name"]); name != "" {
				a = append(a, name)
			}
		}
		return sfObject{"name": n["displayTitle"], "artist": strings.Join(a, ", "), "artistId": artistID, "releaseDate": n["releaseDate"], "label": n["label"], "copyright": n["copyright"], "type": n["type"], "tracks": n["tracksCount"], "discs": n["discsCount"], "explicit": n["isExplicit"]}, nil
	case "radioSearch":
		r := sfObj(sfObj(d["search"])["results"])
		if r == nil || r["livestreams"] == nil {
			return nil, sfPipeError
		}
		items := []sfObject{}
		for _, n := range sfEdges(r["livestreams"]) {
			if s := sfStation(n); s != nil {
				items = append(items, s)
			}
		}
		return sfObject{"items": items}, nil
	case "radioStream":
		n := sfObj(d["livestream"])
		s := sfStation(n)
		if s == nil || sfText(s["id"]) != arg {
			return nil, sfPipeError
		}
		for _, v := range sfArray(n["media"]) {
			m := sfObj(v)
			if u := sfRadioURL(sfText(m["url"])); u != "" {
				s["streamUrl"] = u
				return s, nil
			}
		}
		return nil, errors.New("No public HTTPS stream available")
	case "discover":
		rec := sfObj(sfObj(d["me"])["recommendations"])
		if rec == nil {
			return nil, sfPipeError
		}
		result := sfObject{}
		for _, k := range []string{"playlists", "newReleases", "artists"} {
			items := []sfObject{}
			kind := map[string]string{"playlists": "playlist", "newReleases": "album", "artists": "artist"}[k]
			for _, v := range sfEdges(rec[k]) {
				if r := sfRecommended(v, kind); r != nil {
					items = append(items, r)
				}
			}
			out := k
			if k == "newReleases" {
				out = "albums"
			}
			result[out] = items
		}
		return result, nil
	}
	return nil, sfPipeError
}

// Bounded pagination; partial dates preserve the service's existing order for
// entries whose timestamps are unavailable. No change to the proven library API.
func sfFavoriteDates(session, expected, kind string) (sfObject, error) {
	field := map[string]string{"tracks": "tracks", "albums": "albums", "artists": "artists", "playlists": "playlists"}[kind]
	if field == "" {
		return nil, sfPipeError
	}
	q := `query($after:String){me{id userFavorites{` + field + `(first:50,after:$after){edges{favoritedAt node{id}} pageInfo{hasNextPage endCursor}}}}}`
	dates := sfObject{}
	var cursor interface{}
	ctx, cancel := context.WithTimeout(context.Background(), 25*time.Second)
	defer cancel()
	complete := false
	for i := 0; i < 20 && ctx.Err() == nil; i++ {
		d, e := sfPipeQueryVars(ctx, session, expected, q, sfObject{"after": cursor})
		if e != nil {
			if i == 0 {
				return nil, e
			}
			break
		}
		group := sfObj(sfObj(sfObj(d["me"])["userFavorites"])[field])
		if group == nil {
			break
		}
		for _, v := range sfArray(group["edges"]) {
			edge := sfObj(v)
			id := sfText(sfObj(edge["node"])["id"])
			date := sfText(edge["favoritedAt"])
			if sfValidID(id) && date != "" {
				dates[id] = date
			}
		}
		info := sfObj(group["pageInfo"])
		more, ok := info["hasNextPage"].(bool)
		if !ok {
			break
		}
		if !more {
			complete = true
			break
		}
		next := sfText(info["endCursor"])
		if next == "" || next == cursor {
			break
		}
		cursor = next
	}
	return sfObject{"dates": dates, "complete": complete}, nil
}

// Complete, bounded podcast library. A truncated response is not an empty
// or complete library; do not derive unfavourite state from incomplete data.
func sfPodcastRow(n sfObject) sfObject {
	id, name := sfText(n["id"]), sfText(n["displayTitle"])
	if !sfValidID(id) || name == "" {
		return nil
	}
	return sfObject{"id": id, "name": name, "artworkUrl": sfCover(n["cover"])}
}
func sfFavoritePodcasts(session, expected string) (sfObject, error) {
	const q = `query($after:String){me{id userFavorites{podcasts(first:50,after:$after){edges{favoritedAt node{id displayTitle cover{urls(pictureRequest:{width:300,height:300})}}} pageInfo{hasNextPage endCursor}}}}}`
	ctx, cancel := context.WithTimeout(context.Background(), 45*time.Second)
	defer cancel()
	items := []sfObject{}
	seen := map[string]bool{}
	cursors := map[string]bool{}
	var cursor interface{}
	for page := 0; page < 200 && ctx.Err() == nil; page++ {
		d, e := sfPipeQueryVars(ctx, session, expected, q, sfObject{"after": cursor})
		if e != nil {
			return nil, e
		}
		group := sfObj(sfObj(sfObj(d["me"])["userFavorites"])["podcasts"])
		edges, ok := group["edges"].([]interface{})
		if !ok {
			return nil, sfPipeError
		}
		for _, raw := range edges {
			edge := sfObj(raw)
			item := sfPodcastRow(sfObj(edge["node"]))
			if item == nil {
				return nil, sfPipeError
			}
			id := sfText(item["id"])
			if seen[id] {
				return nil, sfPipeError
			}
			seen[id] = true
			item["addedDate"] = sfText(edge["favoritedAt"])
			items = append(items, item)
		}
		info := sfObj(group["pageInfo"])
		more, ok := info["hasNextPage"].(bool)
		if !ok {
			return nil, sfPipeError
		}
		if !more {
			return sfObject{"items": items}, nil
		}
		next := sfText(info["endCursor"])
		if next == "" || len(next) > 4096 || cursors[next] {
			return nil, sfPipeError
		}
		cursors[next] = true
		cursor = next
	}
	return nil, sfPipeError
}
func SailfishPodcastFavorite(session, expected, id string, on bool) error {
	if !sfValidID(id) {
		return sfPipeError
	}
	name := "removePodcastFromFavorite"
	if on {
		name = "addPodcastToFavorite"
	}
	// name is one of two constants, id is always a GraphQL variable.
	q := `mutation($id:String!){` + name + `(podcastId:$id){podcast{id isFavorite}}}`
	d, e := sfPipeMutation(session, expected, q, sfObject{"id": id})
	if e != nil {
		return e
	}
	podcast := sfObj(sfObj(d[name])["podcast"])
	state, ok := podcast["isFavorite"].(bool)
	if sfText(podcast["id"]) != id || !ok || state != on {
		return sfPipeError
	}
	return nil
}
