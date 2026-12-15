package deezer

import (
	"encoding/json"
	"fmt"
	"testing"
)

func sfFixture(kind string, start, count, total int) []byte {
	rows := make([]map[string]interface{}, 0, count)
	for i := start; i < start+count; i++ {
		rows = append(rows, map[string]interface{}{"ART_ID": fmt.Sprint(i + 1), "ART_NAME": "Artist", "ALB_ID": i + 1, "ALB_TITLE": "Album", "ALB_PICTURE": "0123456789abcdef0123456789abcdef"})
	}
	b, _ := json.Marshal(map[string]interface{}{"results": map[string]interface{}{"TAB": map[string]interface{}{kind: map[string]interface{}{"data": rows, "total": total}}}})
	return b
}
func TestSFParseProfile(t *testing.T) {
	for _, kind := range []string{"artists", "albums"} {
		items, total, err := sfParseProfile(kind, sfFixture(kind, 0, 1, 1))
		if err != nil || total != 1 || len(items) != 1 || items[0].ID != "1" || items[0].ArtworkURL == "" {
			t.Fatalf("%s: %v", kind, err)
		}
	}
	for _, raw := range []string{`{}`, `{"results":{"TAB":{"artists":{"data":null}}}}`, `{"results":{"TAB":{"artists":{"data":[{}]}}}}`} {
		if _, _, err := sfParseProfile("artists", []byte(raw)); err == nil {
			t.Fatal("accepted malformed response")
		}
	}
	items, total, err := sfParseProfile("artists", sfFixture("artists", 0, 0, 0))
	if err != nil || total != 0 || items == nil || len(items) != 0 {
		t.Fatal("empty collection misclassified")
	}
}
func TestSFProfilePagination(t *testing.T) {
	calls := 0
	all, err := sfCollectProfile("albums", func(start, n int) ([]byte, error) {
		calls++
		if start == 0 {
			return sfFixture("albums", 0, 100, 103), nil
		}
		if start != 100 {
			t.Fatalf("bad offset %d", start)
		}
		return sfFixture("albums", 100, 3, 103), nil
	})
	if err != nil || len(all) != 103 || calls != 2 {
		t.Fatalf("pagination: %d %d %v", len(all), calls, err)
	}
	if _, err := sfCollectProfile("artists", func(start, n int) ([]byte, error) { return sfFixture("artists", 0, 100, 300), nil }); err == nil {
		t.Fatal("repeated page accepted")
	}
	if _, err := sfCollectProfile("artists", func(start, n int) ([]byte, error) { return sfFixture("artists", 0, 0, 1), nil }); err == nil {
		t.Fatal("incomplete response accepted")
	}
}
