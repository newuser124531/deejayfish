// SPDX-License-Identifier: AGPL-3.0-only
package main

import (
	"errors"
	"fmt"
	"testing"

	"github.com/Cycl0o0/OpenDeezer/v3/internal/deezer"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/queue"
)

func TestSFPlaylistShuffleReplacesSharedTrackQueue(t *testing.T) {
	old := queue.New()
	old.Set([]deezer.Track{{ID: "1"}, {ID: "2"}}, 0)
	candidate := old.Clone()
	sfLoadCollection(candidate, []deezer.Track{{ID: "1"}, {ID: "3"}, {ID: "3"}, {ID: "4"}}, 0, true)
	if !sfPlaySelection(candidate, true, func(track deezer.Track) error {
		if track.ID != "1" {
			t.Fatalf("shared track selected as first, got %s", track.ID)
		}
		return nil
	}) {
		t.Fatal("could not start the replacement playlist")
	}
	order := candidate.PlaybackOrder()
	if !candidate.Shuffle() || len(order) != 4 || order[0] != 0 {
		t.Fatalf("unexpected shuffle state and order: %v", order)
	}
	for i, row := range order {
		if candidate.Index() != row {
			t.Fatalf("displayed row %d maps to occurrence %d, playing %d", i, row, candidate.Index())
		}
		if track, _ := candidate.Current(); track.ID == "2" {
			t.Fatal("old playlist leaked into the replacement")
		}
		if i+1 < len(order) && !candidate.AdvanceAuto() {
			t.Fatal("shuffle did not advance")
		}
	}
	occurrence := candidate.Index()
	candidate.SetShuffle(false)
	if candidate.PlaybackOrder() != nil || candidate.Index() != occurrence || candidate.Len() != 4 {
		t.Fatal("clearing Shuffle lost the original order or current occurrence")
	}
	if old.Len() != 2 || old.Index() != 0 || old.Tracks()[1].ID != "2" {
		t.Fatal("preparing a replacement modified the playing queue")
	}
}

func TestSFShuffleStartsLargeCollectionAfterUnavailableTrack(t *testing.T) {
	tracks := make([]deezer.Track, 1000)
	for i := range tracks {
		tracks[i].ID = fmt.Sprint(i + 1)
	}
	candidate := queue.New()
	sfLoadCollection(candidate, tracks, 0, true)
	attempts := 0
	play := func(track deezer.Track) error {
		attempts++
		if track.ID == "1" {
			return deezer.ErrUnavailable
		}
		return nil
	}
	if !sfPlaySelection(candidate, true, play) || attempts != 2 || candidate.Len() != 1000 {
		t.Fatalf("large collection failed to start, attempts %d", attempts)
	}
	attempts = 0
	if sfPlaySelection(candidate, true, func(deezer.Track) error {
		attempts++
		return errors.New("connection failed")
	}) || attempts != 1 {
		t.Fatalf("a connection error walked the queue, attempts %d", attempts)
	}
}
