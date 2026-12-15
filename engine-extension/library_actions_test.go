package deezer

import (
	"io"
	"net/http"
	"strings"
	"testing"
)

func TestSFValidateLibraryID(t *testing.T) {
	for _, id := range []string{"1", "1234567890"} {
		if !sfValidID(id) {
			t.Fatal("valid ID rejected")
		}
	}
	for _, id := range []string{"", "0", "01", "-1", "+1", "1/2", "1.0", "18446744073709551616"} {
		if sfValidID(id) {
			t.Fatal("invalid ID accepted")
		}
	}
}

func TestSFTrackLinksMetadata(t *testing.T) {
	client := New("")
	client.http.Transport = rtFunc(func(r *http.Request) (*http.Response, error) {
		if r.URL.Path != "/track/42" {
			t.Fatalf("unexpected track request: %s", r.URL.Path)
		}
		const body = `{"id":42,"title":"Shared song","duration":172,"explicit_lyrics":true,
			"artist":{"id":7,"name":"Artist"},"album":{"id":11,"title":"Album","cover_medium":"https://example.test/cover"}}`
		return &http.Response{StatusCode: http.StatusOK, Body: io.NopCloser(strings.NewReader(body))}, nil
	})

	links, track, err := client.SailfishTrackLinks("42")
	if err != nil {
		t.Fatal(err)
	}
	if track.ID != "42" || track.Name != "Shared song" || track.DurationMS != 172000 || !track.Explicit ||
		track.ArtistLine() != "Artist" || track.AlbumName != "Album" || track.ArtworkURL != "https://example.test/cover" {
		t.Fatalf("unexpected song: %+v", track)
	}
	if links["albumId"] != "11" || links["artistId"] != "7" {
		t.Fatalf("unexpected relationship IDs: %+v", links)
	}
}
