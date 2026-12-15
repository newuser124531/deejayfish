// SPDX-License-Identifier: AGPL-3.0-only
package deezer

import (
	"encoding/json"
	"net"
	"testing"
)

func TestSFPipeURL(t *testing.T) {
	for _, s := range []string{"http://example.com/live", "https://127.0.0.1/live", "https://user:pass@example.com/live", "https://example.local/live", "https://example.com:8443/live"} {
		if sfSafeHTTPS(s) != "" {
			t.Fatalf("accepted unsafe URL: %s", s)
		}
	}
	if sfSafeHTTPS("https://radio.example.com/live") == "" {
		t.Fatal("rejected HTTPS radio")
	}
}
func TestSFPipeStation(t *testing.T) {
	n := sfObject{"id": json.Number("123"), "name": "Station", "cover": sfObject{"urls": []interface{}{"https://other.example.com/art", "https://cdn.dzcdn.net/art"}}}
	r := sfStation(n)
	if r == nil || r["id"] != "123" || r["artworkUrl"] != "https://cdn.dzcdn.net/art" {
		t.Fatalf("unexpected station: %v", r)
	}
	n["id"] = "radio:123"
	if sfStation(n) == nil {
		t.Fatal("opaque station ID rejected")
	}
	n["id"] = "../123"
	if sfStation(n) != nil {
		t.Fatal("invalid ID accepted")
	}
}
func TestSFPipeRecommendations(t *testing.T) {
	n := sfObject{"id": "123", "displayTitle": "Album", "contributors": sfObject{"edges": []interface{}{sfObject{"node": sfObject{"id": "45", "name": "Artist"}}}}}
	r := sfRecommended(n, "album")
	if r["name"] != "Album" || r["artistId"] != "45" || r["artistName"] != "Artist" {
		t.Fatalf("unexpected album: %v", r)
	}
	if sfRecommended(sfObject{"id": "0", "title": "Invalid"}, "playlist") != nil {
		t.Fatal("invalid ID accepted")
	}
}

func TestSFRadioAddressPolicy(t *testing.T) {
	for _, s := range []string{"127.0.0.1", "10.0.0.1", "172.16.0.1", "192.168.0.1", "100.64.0.1", "169.254.169.254", "192.0.2.1", "198.18.1.1", "198.51.100.1", "203.0.113.1", "0.0.0.0", "224.0.0.1", "::1", "::ffff:127.0.0.1", "fe80::1", "fc00::1", "2001:db8::1", "2002::1"} {
		if sfPublicRadioIP(net.ParseIP(s)) {
			t.Errorf("accepted nonpublic address %s", s)
		}
	}
	for _, s := range []string{"1.1.1.1", "8.8.8.8", "2606:4700:4700::1111"} {
		if !sfPublicRadioIP(net.ParseIP(s)) {
			t.Errorf("rejected public address %s", s)
		}
	}
}

func TestSFPodcastRow(t *testing.T) {
	n := sfObject{"id": "123", "displayTitle": "Podcast", "cover": sfObject{"urls": []interface{}{"https://untrusted.example/a", "https://cdn.dzcdn.net/a"}}}
	r := sfPodcastRow(n)
	if r == nil || r["name"] != "Podcast" || r["artworkUrl"] != "https://cdn.dzcdn.net/a" {
		t.Fatalf("bad podcast: %v", r)
	}
	n["id"] = "../123"
	if sfPodcastRow(n) != nil {
		t.Fatal("invalid podcast ID accepted")
	}
	n["id"] = "123"
	n["displayTitle"] = ""
	if sfPodcastRow(n) != nil {
		t.Fatal("missing podcast title accepted")
	}
}
