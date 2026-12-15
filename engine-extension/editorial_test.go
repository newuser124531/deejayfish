package deezer

import (
	"encoding/json"
	"testing"
)

func TestSFEditorial(t *testing.T) {
	if p, e := sfEditorialPath("editorialSelection", "0"); e != nil || p != "/editorial/0/selection" {
		t.Fatal(p, e)
	}
	for _, s := range []string{"../user/me", "1?access_token=x", "https://example.com", "-1"} {
		if _, e := sfEditorialPath("editorialReleases", s); e == nil {
			t.Fatal("accepted path", s)
		}
	}
	d := sfObject{"data": []interface{}{sfObject{"id": json.Number("2"), "title": "Album", "cover_medium": "https://cdn.dzcdn.net/x", "artist": sfObject{"id": json.Number("3"), "name": "Artist"}}, sfObject{"id": "2", "title": "Duplicate"}, sfObject{"id": "bad", "title": "Bad"}}}
	r, e := sfEditorialParse("editorialReleases", d)
	if e != nil || len(sfNextItems(r["albums"])) != 1 || sfNextItems(r["albums"])[0]["artistLine"] != "Artist" {
		t.Fatal(r, e)
	}
	if sfEditorialArtwork("https://external.example/a") != "" {
		t.Fatal("external artwork")
	}
}
