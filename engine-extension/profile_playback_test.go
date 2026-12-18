// SPDX-License-Identifier: AGPL-3.0-only
package deezer

import "testing"

func TestSFReplacementHonoursLinkedProfile(t *testing.T) {
	for _, tc := range []struct {
		name        string
		replacement string
		allowed     bool
	}{
		{"verified non-explicit", `{"TRACK_TOKEN":"new","EXPLICIT_LYRICS":0}`, true},
		{"explicit", `{"TRACK_TOKEN":"new","EXPLICIT_LYRICS":1}`, false},
		{"unknown", `{"TRACK_TOKEN":"new"}`, false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			catalog := &fakeCatalog{
				songs: map[string]string{
					"1": `{"EXPLICIT_LYRICS":0,"FALLBACK":{"SNG_ID":"2"}}`,
					"2": tc.replacement,
				},
				playable: map[string]bool{"new": true},
				previews: map[string]string{"1": "https://preview.test/clip.mp3"},
			}
			c := catalog.client(t)
			c.sfProfile = "1"
			c.sfCookie = "arl=dummy; account_id=1"
			plan, err := c.PrepareStream("1")
			if tc.allowed {
				if err != nil || plan == nil || plan.TrackID != "2" || plan.Preview || !plan.Encrypted {
					t.Fatalf("want the entitled replacement, got (%+v, %v)", plan, err)
				}
			} else if plan != nil || !IsUnavailable(err) {
				t.Fatalf("want unavailable without a preview, got (%+v, %v)", plan, err)
			}
		})
	}
}
