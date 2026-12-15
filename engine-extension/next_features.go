// SPDX-License-Identifier: AGPL-3.0-only
package deezer

import (
	"context"
	"encoding/json"
	"errors"
	"sort"
	"strconv"
	"strings"
	"time"
)

// Read-only queries based on the documented shapes of deezer-python-gql.
// IDs and search terms are bound as variables, never interpolated into documents.
const sfNextTrackFields = `id title duration album{id displayTitle cover{urls(pictureRequest:{width:500,height:500})}} contributors(first:10,roles:[MAIN,FEATURED]){edges{node{... on Artist{id name}}}}`

func sfOpaqueID(s string) bool {
	return len(s) > 0 && len(s) <= 512 && !strings.ContainsAny(s, "\r\n\x00")
}
func sfNumber(v interface{}) int64 {
	n, e := strconv.ParseInt(sfText(v), 10, 64)
	if e != nil {
		return -1
	}
	return n
}
func sfNextTrack(n sfObject) sfObject {
	id, title := sfText(n["id"]), sfText(n["title"])
	duration := sfNumber(n["duration"])
	if !sfValidID(id) || title == "" || duration < 0 || duration > 86400 {
		return nil
	}
	a := sfObj(n["album"])
	names := []string{}
	artists := []sfObject{}
	first := ""
	for _, x := range sfEdges(n["contributors"]) {
		i, name := sfText(x["id"]), sfText(x["name"])
		if !sfValidID(i) || name == "" {
			continue
		}
		if first == "" {
			first = i
		}
		names = append(names, name)
		artists = append(artists, sfObject{"id": i, "name": name})
	}
	return sfObject{"id": id, "name": title, "durationMs": duration * 1000, "albumId": sfText(a["id"]), "albumName": sfText(a["displayTitle"]), "artworkUrl": sfCover(a["cover"]), "artistLine": strings.Join(names, ", "), "artistId": first, "artists": artists}
}
func sfNextFlows(v interface{}) []sfObject {
	out := []sfObject{}
	for _, n := range sfEdges(v) {
		id, name := sfText(n["id"]), sfText(n["title"])
		if !sfOpaqueID(id) || name == "" {
			continue
		}
		out = append(out, sfObject{"id": id, "name": name, "artworkUrl": sfCover(sfObj(n["visuals"])["hardwareSquareIcon"])})
	}
	return out
}
func sfNextLyrics(n sfObject) sfObject {
	out := []sfObject{}
	seen := map[int64]bool{}
	for _, raw := range sfArray(n["synchronizedLines"]) {
		l := sfObj(raw)
		ms := sfNumber(l["milliseconds"])
		line := sfText(l["line"])
		if ms < 0 || ms > 86400000 || line == "" || seen[ms] {
			continue
		}
		seen[ms] = true
		out = append(out, sfObject{"timeMs": ms, "text": line})
	}
	sort.SliceStable(out, func(i, j int) bool { return out[i]["timeMs"].(int64) < out[j]["timeMs"].(int64) })
	return sfObject{"plain": sfText(n["text"]), "synced": out, "copyright": sfText(n["copyright"])}
}

// Use only supplied concert metadata. No geographic lookup or link opening.
func sfNextTours(v interface{}, now time.Time) []sfObject {
	out := []sfObject{}
	seen := map[string]bool{}
	today := now.UTC().Format("2006-01-02")
	for _, n := range sfEdges(v) {
		id, name, date := sfText(n["id"]), sfText(n["name"]), sfText(n["date"])
		if s := sfText(n["status"]); s != "" && s != "PENDING" {
			continue
		}
		if date == "" {
			date = sfText(n["startDate"])
		}
		location := sfText(n["cityName"])
		if location == "" {
			location = sfText(n["location"])
		}
		if !sfOpaqueID(id) || seen[id] || name == "" || len(date) < 10 {
			continue
		}
		day := date[:10]
		if _, e := time.Parse("2006-01-02", day); e != nil || day < today {
			continue
		}
		seen[id] = true
		out = append(out, sfObject{"id": id, "name": name, "date": day, "venue": sfText(n["venue"]), "location": location, "country": sfText(n["countryCode"])})
	}
	sort.SliceStable(out, func(i, j int) bool { return sfText(out[i]["date"]) < sfText(out[j]["date"]) })
	return out
}
func sfNextCredits(n sfObject) sfObject {
	duration := sfNumber(n["duration"])
	if duration < 0 || duration > 864000 {
		duration = 0
	}
	names := []string{}
	for _, v := range sfArray(n["contributorNames"]) {
		if s := sfText(v); s != "" {
			names = append(names, s)
		}
	}
	if len(names) == 0 {
		if s := sfText(n["contributorNames"]); s != "" {
			names = append(names, s)
		}
	}
	return sfObject{"durationMs": duration * 1000, "producer": sfText(n["producerLine"]), "contributors": strings.Join(names, ", ")}
}
func sfNextRead(session, expected, kind, arg string) (sfObject, error) {
	if kind == "playlistDetails" {
		return sfPlaylistPages(session, expected, arg)
	}
	var q string
	switch kind {
	case "flowConfigs":
		q = `query{me{id flowConfigs{moods(first:24){edges{node{id title visuals{hardwareSquareIcon{urls(uiAssetRequest:{width:500,height:500})}}}}} genres(first:24){edges{node{id title visuals{hardwareSquareIcon{urls(uiAssetRequest:{width:500,height:500})}}}}}}}}`
	case "madeForMe":
		q = `query{me{id madeForMe(first:24){edges{node{__typename ... on SmartTracklist{id title subTitle cover{urls(pictureRequest:{width:500,height:500})}} ... on Flow{id title cover{urls(pictureRequest:{width:500,height:500})}}}}}}}`
	case "flowConfig":
		q = `query($id:String!){me{id} flowConfig(flowConfigId:$id){id title tracks{track{` + sfNextTrackFields + `}}}}`
	case "smartTracklist":
		q = `query($id:String!){me{id} smartTracklist(smartTracklistId:$id){id title tracks(first:100){edges{node{` + sfNextTrackFields + `}} pageInfo{hasNextPage}}}}`
	case "artistTours":
		q = `query($id:String!){me{id} artist(artistId:$id){id liveEvents(first:50,types:[CONCERT,FESTIVAL],statuses:[PENDING]){edges{node{id name startDate status venue cityName countryCode}}}}}`
	case "albumCredits":
		q = `query($id:String!){me{id} album(albumId:$id){id duration producerLine contributorNames(roles:[MAIN,FEATURED])}}`
	case "syncedLyrics":
		q = `query($id:String!){me{id} track(trackId:$id){id lyrics{text copyright synchronizedLines{milliseconds line}}}}`
	case "playlistDetails":
		q = `query($id:String!){me{id} playlist(playlistId:$id){id title description isPrivate owner{id} estimatedTracksCount tracks(first:100){edges{node{` + sfNextTrackFields + `}} pageInfo{hasNextPage}}}}`
	default:
		return nil, sfPipeError
	}
	if strings.Contains(q, "$id") && !sfOpaqueID(arg) {
		return nil, sfPipeError
	}
	if (kind == "syncedLyrics" || kind == "playlistDetails" || kind == "artistTours" || kind == "albumCredits") && !sfValidID(arg) {
		return nil, sfPipeError
	}
	d, e := sfPipeQuery(session, expected, q, arg)
	if kind == "artistTours" {
		if e == nil {
			artist := sfObj(d["artist"])
			if sfText(artist["id"]) == arg {
				if live := sfObj(artist["liveEvents"]); live != nil {
					if _, ok := live["edges"].([]interface{}); ok {
						return sfObject{"items": sfNextTours(live, time.Now().UTC())}, nil
					}
				}
			}
		}
		// Compatibility with older service deployments; do not assume an
		// absent/rejected field is an empty concert list.
		d, e = sfPipeQuery(session, expected, `query($id:String!){me{id} artist(artistId:$id){id concerts(first:20){edges{node{id name date venue location countryCode}}}}}`, arg)
	}
	if e != nil {
		return nil, e
	}
	switch kind {
	case "flowConfigs":
		n := sfObj(sfObj(d["me"])["flowConfigs"])
		if n == nil {
			return nil, sfPipeError
		}
		return sfObject{"moods": sfNextFlows(n["moods"]), "genres": sfNextFlows(n["genres"])}, nil
	case "madeForMe":
		n := sfObj(sfObj(d["me"])["madeForMe"])
		if n == nil {
			return nil, sfPipeError
		}
		out := []sfObject{}
		for _, x := range sfEdges(n) {
			if sfText(x["__typename"]) != "SmartTracklist" {
				continue
			}
			id, title := sfText(x["id"]), sfText(x["title"])
			if sfOpaqueID(id) && title != "" {
				out = append(out, sfObject{"id": id, "name": title, "subtitle": sfText(x["subTitle"]), "artworkUrl": sfCover(x["cover"])})
			}
		}
		return sfObject{"items": out}, nil
	case "artistTours":
		n := sfObj(d["artist"])
		if sfText(n["id"]) != arg || sfObj(n["concerts"]) == nil {
			return nil, sfPipeError
		}
		return sfObject{"items": sfNextTours(n["concerts"], time.Now().UTC())}, nil
	case "albumCredits":
		n := sfObj(d["album"])
		if sfText(n["id"]) != arg {
			return nil, sfPipeError
		}
		return sfNextCredits(n), nil
	case "syncedLyrics":
		n := sfObj(d["track"])
		if sfText(n["id"]) != arg || sfObj(n["lyrics"]) == nil {
			return nil, sfPipeError
		}
		return sfNextLyrics(sfObj(n["lyrics"])), nil
	case "playlistDetails", "smartTracklist", "flowConfig":
		key := kind
		if key == "playlistDetails" {
			key = "playlist"
		}
		n := sfObj(d[key])
		if sfText(n["id"]) != arg || sfText(n["title"]) == "" {
			return nil, sfPipeError
		}
		items := []sfObject{}
		total := 0
		more := false
		complete := true
		if key == "flowConfig" {
			for _, v := range sfArray(n["tracks"]) {
				total++
				if t := sfNextTrack(sfObj(sfObj(v)["track"])); t != nil {
					items = append(items, t)
				}
			}
		} else {
			g := sfObj(n["tracks"])
			if g == nil {
				return nil, sfPipeError
			}
			a := sfArray(g["edges"])
			total = len(a)
			for _, v := range a {
				if t := sfNextTrack(sfObj(sfObj(v)["node"])); t != nil {
					items = append(items, t)
				}
			}
			var ok bool
			more, ok = sfObj(g["pageInfo"])["hasNextPage"].(bool)
			complete = ok && !more
		}
		complete = complete && total == len(items)
		if kind == "playlistDetails" {
			seen := map[string]bool{}
			for _, t := range items {
				id := sfText(t["id"])
				if seen[id] {
					complete = false
				}
				seen[id] = true
			}
		}
		return sfObject{"id": arg, "name": sfText(n["title"]), "description": sfText(n["description"]), "private": n["isPrivate"], "owned": sfText(sfObj(n["owner"])["id"]) == expected, "tracks": items, "complete": complete}, nil
	}
	return nil, sfPipeError
}

// Verify the entire old order, including duplicate occurrences. The API only
// names a track ID and predecessor ID, so a duplicate moved track or anchor is
// ambiguous. Unrelated duplicates do not prevent an unambiguous move.
func sfNextMoveAnchor(items []sfObject, expected []string, id string, direction int) (interface{}, error) {
	if len(items) != len(expected) || len(items) < 2 || len(items) > sfPlaylistLimit || !sfValidID(id) || (direction != -1 && direction != 1) {
		return nil, errors.New("invalid order")
	}
	counts := map[string]int{}
	at := -1
	for i, t := range items {
		k := sfText(t["id"])
		if !sfValidID(k) || k != expected[i] {
			return nil, errors.New("playlist changed")
		}
		counts[k]++
		if k == id {
			at = i
		}
	}
	if counts[id] != 1 || at+direction < 0 || at+direction >= len(items) {
		return nil, errors.New("ambiguous move")
	}
	if direction == -1 && at == 1 {
		return nil, nil
	}
	anchor := ""
	if direction == -1 {
		anchor = expected[at-2]
	} else {
		anchor = expected[at+1]
	}
	if counts[anchor] != 1 {
		return nil, errors.New("ambiguous predecessor")
	}
	return anchor, nil
}
func sfNextExpectedMove(order []string, id string, direction int) []string {
	out := append([]string(nil), order...)
	for i, v := range out {
		if v == id && i+direction >= 0 && i+direction < len(out) {
			out[i], out[i+direction] = out[i+direction], out[i]
			return out
		}
	}
	return nil
}
func sfNextDecodeOrder(v interface{}) []string {
	a := sfArray(v)
	out := []string{}
	for _, x := range a {
		out = append(out, sfText(x))
	}
	return out
}
func sfNextItems(v interface{}) []sfObject { a, _ := v.([]sfObject); return a }

// Mutations are fixed documents, with an authenticated owner check immediately
// before the request. The mutation returns its own explicit success evidence.
func sfNextPlaylistEdit(session, expected, kind, arg string) (sfObject, error) {
	var p sfObject
	dec := json.NewDecoder(strings.NewReader(arg))
	dec.UseNumber()
	if len(arg) > 65536 || dec.Decode(&p) != nil {
		return nil, sfPipeError
	}
	id := sfText(p["id"])
	if !sfValidID(id) {
		return nil, sfPipeError
	}
	details, e := sfNextRead(session, expected, "playlistDetails", id)
	if e != nil || details["owned"] != true {
		return nil, sfPipeError
	}
	if kind == "playlistMove" {
		if details["complete"] != true {
			return nil, sfPipeError
		}
		track := sfText(p["track"])
		anchor, e := sfNextMoveAnchor(sfNextItems(details["tracks"]), sfNextDecodeOrder(p["order"]), track, int(sfNumber(p["direction"])))
		if e != nil {
			return nil, sfPipeError
		}
		q := `mutation($playlist:String!,$track:String!,$after:String){moveTrackInPlaylist(input:{playlistId:$playlist,trackId:$track,afterTrackId:$after}){moveStatus}}`
		r, e := sfPipeMutation(session, expected, q, sfObject{"playlist": id, "track": track, "after": anchor})
		if e != nil || sfObj(r["moveTrackInPlaylist"])["moveStatus"] != true {
			return nil, sfPipeError
		}
		want := sfNextExpectedMove(sfNextDecodeOrder(p["order"]), track, int(sfNumber(p["direction"])))
		after, e := sfNextRead(session, expected, "playlistDetails", id)
		if e != nil || after["complete"] != true || after["owned"] != true {
			return nil, sfPipeError
		}
		got := sfNextItems(after["tracks"])
		if len(got) != len(want) {
			return nil, sfPipeError
		}
		for i, t := range got {
			if sfText(t["id"]) != want[i] {
				return nil, sfPipeError
			}
		}

	} else if kind == "playlistUpdate" {
		title, description := strings.TrimSpace(sfText(p["title"])), sfText(p["description"])
		privacy, ok := p["private"].(bool)
		if !ok || title == "" || len(title) > 512 || len(description) > 4096 {
			return nil, sfPipeError
		}
		q := `mutation($playlist:String!,$title:String!,$description:String!,$private:Boolean!){updatePlaylist(input:{playlistId:$playlist,title:$title,description:$description,isPrivate:$private}){playlist{id title}}}`
		r, e := sfPipeMutation(session, expected, q, sfObject{"playlist": id, "title": title, "description": description, "private": privacy})
		if e != nil || sfText(sfObj(sfObj(r["updatePlaylist"])["playlist"])["id"]) != id {
			return nil, sfPipeError
		}
	} else {
		return nil, sfPipeError
	}
	return sfObject{"ok": true}, nil
}

// Offline queued playlist changes are reconciled against verified complete
// membership and ownership. No duplicate adds or deletion/recreation fallback.
func (c *Client) SailfishReconcilePlaylist(session, expected, action, id string, ids []string) error {
	if !c.LoggedIn() || c.UserID() != expected || !sfValidID(id) || (action != "add" && action != "remove") || len(ids) == 0 || len(ids) > 10000 {
		return sfPipeError
	}
	d, e := sfNextRead(session, expected, "playlistDetails", id)
	if e != nil || d["owned"] != true || d["complete"] != true {
		return sfPipeError
	}
	members := map[string]bool{}
	counts := map[string]int{}
	for _, t := range sfNextItems(d["tracks"]) {
		id := sfText(t["id"])
		members[id] = true
		counts[id]++
	}
	out := []string{}
	seen := map[string]bool{}
	for _, v := range ids {
		if !sfValidID(v) {
			return sfPipeError
		}
		if seen[v] {
			continue
		}
		seen[v] = true
		if action == "remove" && counts[v] > 1 {
			return sfPipeError
		}
		if action == "add" && !members[v] || action == "remove" && members[v] {
			out = append(out, v)
		}
	}
	if len(out) == 0 {
		return nil
	}
	return c.SailfishPlaylist(action, id, "", out)
}

const sfPlaylistLimit = 1000

// Each page must belong to the same playlist and owner, and have a unique,
// progressing cursor. Preserve duplicates; never permit a mutation that
// cannot identify a single occurrence.
func sfPlaylistPages(session, expected, id string) (sfObject, error) {
	if !sfValidID(id) {
		return nil, sfPipeError
	}
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	q := `query($id:String!,$after:String){me{id} playlist(playlistId:$id){id title description isPrivate owner{id} estimatedTracksCount tracks(first:100,after:$after){edges{node{` + sfNextTrackFields + `}} pageInfo{hasNextPage endCursor}}}}`
	var after interface{}
	var first sfObject
	items := []sfObject{}
	cursors := map[string]bool{}
	complete := true
	for p := 0; p < 10; p++ {
		d, e := sfPipeQueryVars(ctx, session, expected, q, sfObject{"id": id, "after": after})
		if e != nil {
			return nil, e
		}
		n := sfObj(d["playlist"])
		if sfText(n["id"]) != id || sfText(n["title"]) == "" {
			return nil, sfPipeError
		}
		if first == nil {
			first = n
		} else if sfText(sfObj(n["owner"])["id"]) != sfText(sfObj(first["owner"])["id"]) || sfNumber(n["estimatedTracksCount"]) != sfNumber(first["estimatedTracksCount"]) {
			return nil, sfPipeError
		}
		g := sfObj(n["tracks"])
		if g == nil {
			return nil, sfPipeError
		}
		for _, v := range sfArray(g["edges"]) {
			t := sfNextTrack(sfObj(sfObj(v)["node"]))
			if t == nil {
				complete = false
				continue
			}
			items = append(items, t)
			if len(items) > sfPlaylistLimit {
				return nil, sfPipeError
			}
		}
		pi := sfObj(g["pageInfo"])
		more, ok := pi["hasNextPage"].(bool)
		if !ok {
			return nil, sfPipeError
		}
		if !more {
			if count := sfNumber(first["estimatedTracksCount"]); count > 0 && count != int64(len(items)) {
				complete = false
			}
			return sfObject{"id": id, "name": sfText(first["title"]), "description": sfText(first["description"]), "private": first["isPrivate"], "owned": sfText(sfObj(first["owner"])["id"]) == expected, "tracks": items, "complete": complete}, nil
		}
		cursor := sfText(pi["endCursor"])
		if cursor == "" || len(cursor) > 2048 || cursors[cursor] || len(sfArray(g["edges"])) == 0 {
			return nil, sfPipeError
		}
		cursors[cursor] = true
		after = cursor
	}
	return sfObject{"id": id, "name": sfText(first["title"]), "description": sfText(first["description"]), "private": first["isPrivate"], "owned": sfText(sfObj(first["owner"])["id"]) == expected, "tracks": items, "complete": false}, nil
}
