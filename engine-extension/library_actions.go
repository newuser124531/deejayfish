// SPDX-License-Identifier: AGPL-3.0-only
package deezer

import (
	"encoding/json"
	"fmt"
	"strconv"
	"strings"
)

func sfValidID(id string) bool {
	n, err := strconv.ParseUint(id, 10, 64)
	return err == nil && n > 0 && strconv.FormatUint(n, 10) == id
}

// Explicit, allowlisted library mutations for the signed-in account. Never
// accept a gateway method name or arbitrary JSON from the UI.
func (c *Client) SailfishFavorite(kind, id string, on bool) error {
	if !c.LoggedIn() || !sfValidID(id) {
		return fmt.Errorf("invalid library request")
	}
	var method, key string
	switch kind {
	case "track":
		if on {
			return c.AddFavoriteTrack(id)
		}
		return c.RemoveFavoriteTrack(id)
	case "album":
		method, key = "album.deleteFavorite", "ALB_ID"
		if on {
			method = "album.addFavorite"
		}
	case "artist":
		method, key = "artist.deleteFavorite", "ART_ID"
		if on {
			method = "artist.addFavorite"
		}
	case "playlist":
		method, key = "playlist.deleteFavorite", "PLAYLIST_ID"
		if on {
			method, key = "playlist.addFavorite", "PARENT_PLAYLIST_ID"
		}
	default:
		return fmt.Errorf("unknown library type")
	}
	b, _ := json.Marshal(map[string]string{key: id})
	_, err := c.gw(method, string(b))
	return err
}

// All IDs are checked before making a single server-side playlist mutation.
// A newly created playlist is private (status 1), including when seeded.
func (c *Client) SailfishPlaylist(action, id, title string, ids []string) error {
	if !c.LoggedIn() || len(ids) > 10000 {
		return fmt.Errorf("invalid playlist request")
	}
	for _, v := range ids {
		if !sfValidID(v) {
			return fmt.Errorf("invalid track")
		}
	}
	if action == "create" {
		title = strings.TrimSpace(title)
		if title == "" || len(title) > 512 {
			return fmt.Errorf("invalid title")
		}
		name, _ := json.Marshal(title)
		_, err := c.gw("playlist.create", fmt.Sprintf(`{"title":%s,"description":"","songs":%s,"status":1}`, name, songsArray(ids)))
		return err
	}
	if !sfValidID(id) || len(ids) == 0 {
		return fmt.Errorf("invalid playlist")
	}
	method := "playlist.addSongs"
	if action == "remove" {
		method = "playlist.deleteSongs"
	} else if action != "add" {
		return fmt.Errorf("invalid operation")
	}
	_, err := c.gw(method, fmt.Sprintf(`{"playlist_id":%s,"songs":%s}`, jsonEsc(id), songsArray(ids)))
	return err
}

// Resolve song metadata and relationship IDs in one request.
func (c *Client) SailfishTrackLinks(id string) (map[string]string, Track, error) {
	if !sfValidID(id) {
		return nil, Track{}, fmt.Errorf("invalid track")
	}
	raw, err := c.restGet("/track/" + id)
	if err != nil {
		return nil, Track{}, err
	}
	var t struct {
		restTrackDTO
		Album struct {
			ID    json.Number `json:"id"`
			Title string      `json:"title"`
			Cover string      `json:"cover_medium"`
		} `json:"album"`
	}
	if err = json.Unmarshal(raw, &t); err != nil {
		return nil, Track{}, err
	}
	if !sfValidID(t.Artist.ID.String()) && !sfValidID(t.Album.ID.String()) {
		return nil, Track{}, fmt.Errorf("missing links")
	}
	track := t.restTrackDTO.toTrack()
	track.AlbumName = t.Album.Title
	track.ArtworkURL = t.Album.Cover
	return map[string]string{"artistId": t.Artist.ID.String(), "artistName": t.Artist.Name, "albumId": t.Album.ID.String(), "albumName": t.Album.Title, "artworkUrl": t.Album.Cover}, track, nil
}
