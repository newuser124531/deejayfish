// SPDX-License-Identifier: AGPL-3.0-only
// Minimal platform configuration glue. No streaming, decryption or entitlement logic.
package main

/*
#include <stdlib.h>
*/
import "C"

import (
	"encoding/json"
	"errors"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/bridge"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/config"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/deezer"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/mediacache"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/sfnetwork"
	"os"
	"path/filepath"
)

//export SFNetworkChanged
func SFNetworkChanged(online C.int) { sfnetwork.Change(online != 0) }

//export SFNetworkStop
func SFNetworkStop() { sfnetwork.Stop() }

//export SFPrepareNext
func SFPrepareNext() { prepareQueuedSuccessor() }

// Configured once before the player or its cache is created.
var sfMediaPath *string

func sfOpenMediaCache(configDir string, limit int64) (*mediacache.Cache, error) {
	path := filepath.Join(configDir, "mediacache")
	if sfMediaPath != nil {
		path = *sfMediaPath
	}
	if path == "" {
		return nil, errors.New("offline storage unavailable")
	}
	return mediacache.New(path, limit)
}

//export SFConfigure
func SFConfigure(dir, mediaDir *C.char, cacheMB C.int) C.int {
	path := C.GoString(dir)
	media := C.GoString(mediaDir)
	if !filepath.IsAbs(path) || path == "/" || (media != "" && (!filepath.IsAbs(media) || media == "/")) || cacheMB < 256 || cacheMB > 32768 {
		return 0
	}
	if err := os.MkdirAll(path, 0700); err != nil {
		return 0
	}
	config.SetBaseDir(path)
	sfMediaPath = &media
	// Go has its own environment snapshot; set these inside the Go runtime.
	if os.Setenv("OPENDEEZER_CONTROL", "0") != nil {
		return 0
	}
	_ = os.Unsetenv("OPENDEEZER_DISCORD_APP_ID")
	if err := os.WriteFile(filepath.Join(path, "discord-app-id.txt"), nil, 0600); err != nil {
		return 0
	}
	if err := os.Setenv("OPENDEEZER_DISABLE_ADS", "0"); err != nil {
		return 0
	}
	_ = os.Unsetenv("DEEZER_ARL")
	_ = os.Unsetenv("OPENDEEZER_CONNECT_PEERS")
	if err := config.SaveMedia(config.Media{MediaCacheMB: int(cacheMB)}); err != nil {
		return 0
	}
	return 1
}

//export SFVerifyRetainedAccount
func SFVerifyRetainedAccount(session, expectedID *C.char) C.int {
	expected := C.GoString(expectedID)
	if expected == "" {
		return 0
	}
	c := deezer.NewSailfish(C.GoString(session))
	if c.Login() != nil || c.UserID() != expected {
		return 0
	}
	return 1
}

//export SFProfileLibrary
func SFProfileLibrary(session, tab, expectedID *C.char) *C.char {
	// Separate read-only client: no changes to the running audio engine, cache,
	// or playback session. Never return upstream error bodies or credentials.
	kind := C.GoString(tab)
	if kind != "artists" && kind != "albums" {
		return C.CString(`{"error":"Unsupported library"}`)
	}
	c := deezer.NewSailfish(C.GoString(session))
	if err := c.Login(); err != nil || c.UserID() != C.GoString(expectedID) {
		return C.CString(`{"error":"Could not verify library account"}`)
	}
	items, err := c.SailfishProfileLibrary(kind)
	if err != nil {
		return C.CString(`{"error":"Could not load profile collection"}`)
	}
	result, err := json.Marshal(map[string]interface{}{"items": items})
	if err != nil {
		return C.CString(`{"error":"Invalid library result"}`)
	}
	return C.CString(string(result))
}

//export SFMutateLibrary
func SFMutateLibrary(session, expectedID, payload *C.char) *C.char {
	var r struct {
		Action    string   `json:"action"`
		Kind      string   `json:"kind"`
		ID        string   `json:"id"`
		Title     string   `json:"title"`
		On        bool     `json:"on"`
		IDs       []string `json:"ids"`
		Reconcile bool     `json:"reconcile"`
	}
	if json.Unmarshal([]byte(C.GoString(payload)), &r) != nil {
		return C.CString(`{"error":"Invalid library operation"}`)
	}
	c := deezer.NewSailfish(C.GoString(session))
	if c.Login() != nil || c.UserID() != C.GoString(expectedID) {
		return C.CString(`{"error":"Account verification failed"}`)
	}
	var err error
	if r.Action == "favorite" && r.Kind == "podcast" {
		err = deezer.SailfishPodcastFavorite(C.GoString(session), C.GoString(expectedID), r.ID, r.On)
	} else if r.Action == "favorite" {
		err = c.SailfishFavorite(r.Kind, r.ID, r.On)
	} else if r.Reconcile && r.Action != "create" {
		err = c.SailfishReconcilePlaylist(C.GoString(session), C.GoString(expectedID), r.Action, r.ID, r.IDs)
	} else {
		err = c.SailfishPlaylist(r.Action, r.ID, r.Title, r.IDs)
	}
	if err != nil {
		return C.CString(`{"error":"Library operation failed"}`)
	}
	return C.CString(`{"ok":true}`)
}

//export SFTrackLinks
func SFTrackLinks(id *C.char) *C.char {
	requested := C.GoString(id)
	links, track, err := deezer.New("").SailfishTrackLinks(requested)
	if err != nil {
		return C.CString(`{"error":"Could not load track links"}`)
	}
	result := make(map[string]any, len(links)+1)
	for key, value := range links {
		result[key] = value
	}
	if track.ID == requested && track.Name != "" {
		song := bridge.FromTrack(track)
		result["track"] = struct {
			bridge.Track
			AlbumID string `json:"albumId,omitempty"`
		}{song, links["albumId"]}
	}
	return jsonStr(result, nil)
}

//export SFRemoveDownloads
func SFRemoveDownloads(dir, ids *C.char) *C.char {
	var selection []string
	if json.Unmarshal([]byte(C.GoString(ids)), &selection) != nil {
		return C.CString(`{"error":"Invalid download selection"}`)
	}
	if mediacache.SailfishRemoveTracks(C.GoString(dir), selection) != nil {
		return C.CString(`{"error":"Could not remove downloads"}`)
	}
	return C.CString(`{"ok":true}`)
}

//export SFPipe
func SFPipe(session, expected, kind, arg *C.char) *C.char {
	r, err := deezer.SailfishPipe(C.GoString(session), C.GoString(expected), C.GoString(kind), C.GoString(arg))
	if err != nil {
		return C.CString(`{"error":"Deezer information or live-radio request failed"}`)
	}
	b, err := json.Marshal(r)
	if err != nil {
		return C.CString(`{"error":"Invalid response"}`)
	}
	return C.CString(string(b))
}

//export SFSetPins
func SFSetPins(dir, ids *C.char) C.int {
	var selection []string
	if json.Unmarshal([]byte(C.GoString(ids)), &selection) != nil {
		return 0
	}
	if mediacache.SailfishSetPins(C.GoString(dir), selection) != nil {
		return 0
	}
	return 1
}

//export SFSetProfileContext
func SFSetProfileContext(id *C.char) C.int {
	if deezer.SetSailfishProfile(C.GoString(id)) {
		return 1
	}
	return 0
}

//export SFVerifyLinkedProfile
func SFVerifyLinkedProfile(session, primary, selected *C.char) C.int {
	if deezer.VerifySailfishLinkedProfile(C.GoString(session), C.GoString(primary), C.GoString(selected)) {
		return 1
	}
	return 0
}

//export SFFamilyList
func SFFamilyList(session, primary, active *C.char) *C.char {
	rows, err := deezer.SailfishFamilyList(C.GoString(session), C.GoString(primary), C.GoString(active))
	if err != nil {
		return C.CString(`{"error":"Family profiles could not be verified"}`)
	}
	b, err := json.Marshal(map[string]interface{}{"items": rows})
	if err != nil {
		return C.CString(`{"error":"Invalid profile response"}`)
	}
	return C.CString(string(b))
}

//export SFAlbumCatalog
func SFAlbumCatalog(id *C.char) *C.char {
	tracks, err := deezer.New("").SailfishAlbumCatalog(C.GoString(id))
	if err != nil {
		return C.CString(`{"error":"Album track list could not be verified"}`)
	}
	return jsonStr(map[string]any{"tracks": bridge.FromTracks(tracks), "complete": true}, nil)
}
