// SPDX-License-Identifier: AGPL-3.0-only
// Read-only saved artists/albums, using the same authenticated profile gateway
// that the pinned engine uses for playlists. No playback or entitlement changes.
package deezer

import (
	"encoding/json"
	"fmt"
	"regexp"
	"strconv"
)

type sfLibraryItem struct {
	ID         string `json:"id"`
	Name       string `json:"name"`
	ArtistLine string `json:"artistLine,omitempty"`
	ArtistID   string `json:"artistId,omitempty"`
	ArtworkURL string `json:"artworkUrl,omitempty"`
}

var sfImageHash = regexp.MustCompile(`^[0-9a-fA-F]{32}$`)

func sfArtwork(kind, id, hash string) string {
	if sfImageHash.MatchString(hash) {
		typ := "cover"
		if kind == "artists" {
			typ = "artist"
		}
		return "https://e-cdns-images.dzcdn.net/images/" + typ + "/" + hash + "/500x500-000000-80-0-0.jpg"
	}
	typ := "album"
	if kind == "artists" {
		typ = "artist"
	}
	return "https://api.deezer.com/" + typ + "/" + id + "/image"
}

func sfParseProfile(kind string, body []byte) ([]sfLibraryItem, int, error) {
	if kind != "artists" && kind != "albums" {
		return nil, -1, fmt.Errorf("unsupported library")
	}
	var env struct {
		Results struct {
			Tab map[string]struct {
				Data  json.RawMessage `json:"data"`
				Total json.Number     `json:"total"`
			} `json:"TAB"`
		} `json:"results"`
	}
	if err := json.Unmarshal(body, &env); err != nil {
		return nil, -1, fmt.Errorf("invalid profile response")
	}
	tab, ok := env.Results.Tab[kind]
	if !ok || len(tab.Data) == 0 || (string(tab.Data) == "null" && tab.Total.String() != "0") {
		return nil, -1, fmt.Errorf("profile collection missing")
	}
	var rows []struct {
		ArtistID      json.Number `json:"ART_ID"`
		ArtistName    string      `json:"ART_NAME"`
		ArtistPicture string      `json:"ART_PICTURE"`
		AlbumID       json.Number `json:"ALB_ID"`
		AlbumTitle    string      `json:"ALB_TITLE"`
		AlbumPicture  string      `json:"ALB_PICTURE"`
	}
	if err := json.Unmarshal(tab.Data, &rows); err != nil {
		return nil, -1, fmt.Errorf("invalid profile collection")
	}
	out := make([]sfLibraryItem, 0, len(rows))
	for _, row := range rows {
		id, name, picture, artist := row.AlbumID.String(), row.AlbumTitle, row.AlbumPicture, row.ArtistName
		if kind == "artists" {
			id, name, picture, artist = row.ArtistID.String(), row.ArtistName, row.ArtistPicture, ""
		}
		n, err := strconv.ParseUint(id, 10, 64)
		if err != nil || n == 0 || name == "" {
			return nil, -1, fmt.Errorf("invalid library item")
		}
		artistID := ""
		if kind == "albums" {
			artistID = row.ArtistID.String()
		}
		out = append(out, sfLibraryItem{ID: id, Name: name, ArtistLine: artist, ArtistID: artistID, ArtworkURL: sfArtwork(kind, id, picture)})
	}
	total := -1
	if tab.Total != "" {
		n, err := strconv.Atoi(tab.Total.String())
		if err != nil || n < 0 {
			return nil, -1, fmt.Errorf("invalid library total")
		}
		total = n
	}
	return out, total, nil
}

func sfCollectProfile(kind string, fetch func(int, int) ([]byte, error)) ([]sfLibraryItem, error) {
	const pageSize = 100
	const limit = 10000
	all := make([]sfLibraryItem, 0)
	seen := map[string]bool{}
	for start := 0; start < limit; {
		raw, err := fetch(start, pageSize)
		if err != nil {
			return nil, err
		}
		page, total, err := sfParseProfile(kind, raw)
		if err != nil {
			return nil, err
		}
		if total > limit || len(page) > limit-start {
			return nil, fmt.Errorf("library exceeds safety limit")
		}
		added := 0
		for _, item := range page {
			if !seen[item.ID] {
				seen[item.ID] = true
				all = append(all, item)
				added++
			}
		}
		if len(page) > 0 && added == 0 {
			return nil, fmt.Errorf("library pagination repeated")
		}
		start += len(page)
		if total >= 0 && start >= total {
			return all, nil
		}
		if len(page) == 0 {
			if total > start {
				return nil, fmt.Errorf("incomplete library")
			}
			return all, nil
		}
		if total < 0 && len(page) < pageSize {
			return all, nil
		}
	}
	return nil, fmt.Errorf("library exceeds safety limit")
}

// SailfishProfileLibrary fetches the current signed-in user's own library.
func (c *Client) SailfishProfileLibrary(kind string) ([]sfLibraryItem, error) {
	if kind != "artists" && kind != "albums" {
		return nil, fmt.Errorf("unsupported library")
	}
	if !c.LoggedIn() || c.uid() == "" {
		return nil, fmt.Errorf("not signed in")
	}
	return sfCollectProfile(kind, func(index, nb int) ([]byte, error) {
		body, err := json.Marshal(map[string]interface{}{"user_id": c.uid(), "tab": kind, "nb": nb, "index": index})
		if err != nil {
			return nil, err
		}
		return c.gw("deezer.pageProfile", string(body))
	})
}
