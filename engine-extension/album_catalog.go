// SPDX-License-Identifier: AGPL-3.0-only
package deezer

import (
	"encoding/json"
	"fmt"
)

// SailfishAlbumCatalog returns the complete service sequence, including all
// discs. Never mark a partial page chain or an unknown total at the cap complete.
func (c *Client) SailfishAlbumCatalog(id string) ([]Track, error) {
	return sfAlbumCatalog(c.restGet, id)
}

func sfAlbumCatalog(fetch func(string) ([]byte, error), id string) ([]Track, error) {
	if !sfValidID(id) {
		return nil, fmt.Errorf("invalid album")
	}
	var out []Track
	total := -1
	for len(out) < maxTracks {
		raw, err := fetch(fmt.Sprintf("/album/%s/tracks?limit=%d&index=%d", id, albumPageSize, len(out)))
		if err != nil {
			return nil, err
		}
		var page struct {
			Data  *[]restTrackDTO `json:"data"`
			Next  string          `json:"next"`
			Total *int            `json:"total"`
		}
		if err = json.Unmarshal(raw, &page); err != nil {
			return nil, err
		}
		if page.Data == nil || len(*page.Data) == 0 || len(*page.Data) > albumPageSize || len(out)+len(*page.Data) > maxTracks {
			return nil, fmt.Errorf("invalid or incomplete album listing")
		}
		if page.Total != nil {
			if *page.Total < 1 || *page.Total > maxTracks || (total >= 0 && total != *page.Total) {
				return nil, fmt.Errorf("inconsistent album total")
			}
			total = *page.Total
		}
		for _, dto := range *page.Data {
			t := dto.toTrack()
			if !sfValidID(t.ID) {
				return nil, fmt.Errorf("invalid album track")
			}
			// Parent album is authoritative for this listing, even when the
			// service omits the nested album object.
			t.AlbumID = id
			out = append(out, t)
		}
		if total >= 0 && len(out) > total {
			return nil, fmt.Errorf("album total exceeded")
		}
		if page.Next == "" {
			if (total >= 0 && len(out) != total) || (total < 0 && len(out) >= maxTracks) {
				return nil, fmt.Errorf("album listing truncated")
			}
			return out, nil
		}
		// Follow only a fresh numeric index on the fixed REST endpoint, never
		// a remotely supplied next URL. Reject inconsistent pagination.
		if (total >= 0 && len(out) >= total) || len(*page.Data) < albumPageSize {
			return nil, fmt.Errorf("inconsistent album pagination")
		}
	}
	return nil, fmt.Errorf("album listing exceeds limit")
}
