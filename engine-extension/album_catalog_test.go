// SPDX-License-Identifier: AGPL-3.0-only
package deezer

import (
	"encoding/json"
	"fmt"
	"strings"
	"testing"
)

func sfAlbumPageForTest(first, n, total int, next string) []byte {
	data := make([]map[string]any, 0, n)
	for i := 0; i < n; i++ {
		data = append(data, map[string]any{"id": first + i, "title": fmt.Sprintf("Song %d", first+i), "track_position": i%10 + 1, "artist": map[string]any{"id": 7, "name": "Artist"}})
	}
	b, _ := json.Marshal(map[string]any{"data": data, "total": total, "next": next})
	return b
}
func TestSFAlbumCatalogServiceOrder(t *testing.T) {
	var calls []string
	got, err := sfAlbumCatalog(func(path string) ([]byte, error) {
		calls = append(calls, path)
		if len(calls) == 1 {
			return sfAlbumPageForTest(1, 100, 103, "https://untrusted.invalid/next"), nil
		}
		return sfAlbumPageForTest(101, 3, 103, ""), nil
	}, "42")
	if err != nil || len(got) != 103 || len(calls) != 2 || !strings.HasSuffix(calls[1], "index=100") {
		t.Fatalf("wrong page chain: %v %d %v", err, len(got), calls)
	}
	for i, x := range got {
		if x.ID != fmt.Sprint(i+1) || x.AlbumID != "42" {
			t.Fatalf("order/identity mismatch at %d: %+v", i, x)
		}
	}
}
func TestSFAlbumCatalogRejectsPartial(t *testing.T) {
	cases := []struct {
		name  string
		pages [][]byte
	}{
		{"short total", [][]byte{sfAlbumPageForTest(1, 2, 3, "")}},
		{"empty", [][]byte{[]byte(`{"data":[],"total":0}`)}},
		{"absent data", [][]byte{[]byte(`{"total":1}`)}},
		{"invalid ID", [][]byte{[]byte(`{"data":[{"id":0}],"total":1}`)}},
		{"short next", [][]byte{sfAlbumPageForTest(1, 2, 3, "next")}},
		{"changing total", [][]byte{sfAlbumPageForTest(1, 100, 103, "next"), sfAlbumPageForTest(101, 3, 104, "")}},
		{"next after total", [][]byte{sfAlbumPageForTest(1, 100, 100, "next")}},
		{"failure after first page", [][]byte{sfAlbumPageForTest(1, 100, 103, "next")}},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			i := 0
			got, err := sfAlbumCatalog(func(string) ([]byte, error) {
				if i >= len(c.pages) {
					return nil, fmt.Errorf("network")
				}
				b := c.pages[i]
				i++
				return b, nil
			}, "42")
			if err == nil || got != nil {
				t.Fatalf("partial catalog accepted: %v %v", got, err)
			}
		})
	}
	if _, err := sfAlbumCatalog(func(string) ([]byte, error) { t.Fatal("invalid ID made request"); return nil, nil }, "../42"); err == nil {
		t.Fatal("invalid ID accepted")
	}
}
func TestSFAlbumIdentityWireSource(t *testing.T) {
	var g gwTrackDTO
	if err := json.Unmarshal([]byte(`{"SNG_ID":"42","ALB_ID":"19","SNG_TITLE":"Song"}`), &g); err != nil || g.toTrack().AlbumID != "19" {
		t.Fatalf("gateway album identity lost: %v", err)
	}
	var d restTrackDTO
	if err := json.Unmarshal([]byte(`{"id":42,"album":{"id":19},"track_position":2}`), &d); err != nil || d.toTrack().AlbumID != "19" {
		t.Fatalf("REST album identity lost: %v", err)
	}
}
