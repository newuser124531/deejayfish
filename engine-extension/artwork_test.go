// SPDX-License-Identifier: AGPL-3.0-only
package main

import "testing"

func TestSFArtworkHostPolicy(t *testing.T) {
	for _, u := range []string{"https://e-cdns-images.dzcdn.net/images/cover/test.jpg", "https://www.deezer.com/cover"} {
		if !sfArtworkURL(u) {
			t.Fatal("rejected approved host")
		}
	}
	for _, u := range []string{"http://deezer.com/cover", "https://deezer.com.example.org/cover", "https://user@deezer.com/cover", "https://deezer.com:8443/cover", "https://127.0.0.1/cover"} {
		if sfArtworkURL(u) {
			t.Fatal("accepted unapproved URL")
		}
	}
}
