// SPDX-License-Identifier: AGPL-3.0-only
package deezer

import (
	"encoding/json"
	"testing"
	"time"
)

func TestSFNextTrack(t *testing.T) {
	n := sfObject{"id": "12", "title": "Track", "duration": json.Number("185"), "album": sfObject{"id": "9", "displayTitle": "Album", "cover": sfObject{"urls": []interface{}{"https://cdn.dzcdn.net/a"}}}, "contributors": sfObject{"edges": []interface{}{sfObject{"node": sfObject{"id": "3", "name": "Artist"}}}}}
	r := sfNextTrack(n)
	if r == nil || r["durationMs"] != int64(185000) || r["artistId"] != "3" || r["albumId"] != "9" || r["artworkUrl"] != "https://cdn.dzcdn.net/a" {
		t.Fatalf("bad track: %v", r)
	}
	n["duration"] = json.Number("-1")
	if sfNextTrack(n) != nil {
		t.Fatal("accepted negative duration")
	}
}
func TestSFNextMove(t *testing.T) {
	items := []sfObject{{"id": "1"}, {"id": "2"}, {"id": "3"}, {"id": "4"}}
	order := []string{"1", "2", "3", "4"}
	for _, c := range []struct {
		id     string
		d      int
		anchor interface{}
	}{{"2", -1, nil}, {"3", -1, "1"}, {"2", 1, "3"}} {
		got, e := sfNextMoveAnchor(items, order, c.id, c.d)
		if e != nil || got != c.anchor {
			t.Fatalf("move %+v -> %v %v", c, got, e)
		}
	}
	for _, c := range []struct {
		order []string
		id    string
		d     int
	}{{[]string{"2", "1", "3", "4"}, "2", 1}, {order, "1", -1}, {order, "4", 1}, {order, "2", 0}, {order, "9", 1}, {order[:3], "2", 1}} {
		if _, e := sfNextMoveAnchor(items, c.order, c.id, c.d); e == nil {
			t.Fatalf("accepted invalid move %+v", c)
		}
	}
	if _, e := sfNextMoveAnchor([]sfObject{{"id": "1"}, {"id": "1"}}, []string{"1", "1"}, "1", 1); e == nil {
		t.Fatal("accepted duplicate")
	}
}
func TestSFNextLyrics(t *testing.T) {
	r := sfNextLyrics(sfObject{"text": "plain", "synchronizedLines": []interface{}{sfObject{"milliseconds": json.Number("4000"), "line": "second"}, sfObject{"milliseconds": json.Number("1000"), "line": "first"}, sfObject{"milliseconds": json.Number("1000"), "line": "duplicate"}, sfObject{"milliseconds": json.Number("-1"), "line": "invalid"}}})
	lines := sfNextItems(r["synced"])
	if len(lines) != 2 || lines[0]["timeMs"] != int64(1000) || lines[1]["timeMs"] != int64(4000) || lines[0]["text"] != "first" {
		t.Fatalf("bad lyric order: %v", r)
	}
}
func TestSFNextFlows(t *testing.T) {
	r := sfNextFlows(sfObject{"edges": []interface{}{sfObject{"node": sfObject{"id": "mood:happy", "title": "Happy", "visuals": sfObject{"hardwareSquareIcon": sfObject{"urls": []interface{}{"https://untrusted.example/a", "https://cdn.dzcdn.net/a"}}}}}, sfObject{"node": sfObject{"id": "bad\n", "title": "Invalid"}}}})
	if len(r) != 1 || r[0]["id"] != "mood:happy" || r[0]["artworkUrl"] != "https://cdn.dzcdn.net/a" {
		t.Fatalf("bad flows: %v", r)
	}
}

func TestSFNextTours(t *testing.T) {
	e := func(id, date string) sfObject {
		return sfObject{"node": sfObject{"id": id, "name": "Concert", "date": date, "venue": "Venue"}}
	}
	now := time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC)
	r := sfNextTours(sfObject{"edges": []interface{}{e("3", "2026-03-01T10:00:00Z"), e("1", "2025-12-31"), e("2", "2026-02-01"), e("2", "2026-04-01"), e("4", "invalid date")}}, now)
	if len(r) != 2 || r[0]["id"] != "2" || r[1]["id"] != "3" {
		t.Fatalf("bad tour dates: %v", r)
	}
}
func TestSFNextCredits(t *testing.T) {
	r := sfNextCredits(sfObject{"duration": json.Number("3600"), "producerLine": "Producer", "contributorNames": []interface{}{"A", "B"}})
	if r["durationMs"] != int64(3600000) || r["contributors"] != "A, B" {
		t.Fatalf("bad credits: %v", r)
	}
}

func TestSFDuplicatePlaylistMoves(t *testing.T) {
	items := []sfObject{{"id": "1"}, {"id": "1"}, {"id": "2"}, {"id": "3"}, {"id": "4"}}
	order := []string{"1", "1", "2", "3", "4"}
	if v, e := sfNextMoveAnchor(items, order, "2", 1); e != nil || v != "3" {
		t.Fatal(v, e)
	}
	if v, e := sfNextMoveAnchor(items, order, "4", -1); e != nil || v != "2" {
		t.Fatal(v, e)
	}
	for _, c := range []struct {
		id string
		d  int
	}{{"1", 1}, {"2", -1}, {"3", -1}} {
		if _, e := sfNextMoveAnchor(items, order, c.id, c.d); e == nil {
			t.Fatal("accepted ambiguous move", c)
		}
	}
	r := sfNextExpectedMove(order, "4", -1)
	if r[3] != "4" || r[4] != "3" || r[0] != "1" || r[1] != "1" {
		t.Fatal(r)
	}
}

func TestSFNextLiveTours(t *testing.T) {
	event := func(id, date, status string) sfObject {
		return sfObject{"node": sfObject{"id": id, "name": "Festival", "startDate": date, "status": status, "cityName": "London", "venue": "Venue", "countryCode": "GB"}}
	}
	now := time.Date(2026, 12, 6, 0, 0, 0, 0, time.UTC)
	r := sfNextTours(sfObject{"edges": []interface{}{event("3", "2027-06-01T15:00:00Z", "PENDING"), event("1", "2026-12-05", "PENDING"), event("2", "2026-12-10", "PENDING"), event("4", "2027-01-01", "CANCELLED"), event("5", "2027-02-30", "PENDING")}}, now)
	if len(r) != 2 || r[0]["id"] != "2" || r[1]["id"] != "3" || r[0]["location"] != "London" || r[0]["country"] != "GB" {
		t.Fatalf("bad live events: %v", r)
	}
}
