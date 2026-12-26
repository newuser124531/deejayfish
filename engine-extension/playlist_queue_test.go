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

func TestSFShuffleQueueEditsKeepPlaybackOrder(t *testing.T) {
	q := queue.New()
	sfLoadCollection(q, []deezer.Track{{ID: "1"}, {ID: "2"}, {ID: "2"}, {ID: "3"}}, 0, true)
	before := q.PlaybackOrder()
	source := before[3]
	if sfChangeShuffleOrder(q, 3, 1, 0, before[2], before[1]) {
		t.Fatal("a stale displayed row moved a different occurrence")
	}
	if !sfChangeShuffleOrder(q, 3, 1, 0, source, before[1]) {
		t.Fatal("could not move a shuffled row to play next")
	}
	if q.Index() != 0 || !q.Shuffle() || q.PlaybackOrder()[1] != source {
		t.Fatal("the edit changed the active occurrence or the shuffle setting")
	}
	q.InsertAfterCurrent(deezer.Track{ID: "4"})
	q.AppendInPlaybackOrder(deezer.Track{ID: "5"})
	if upcoming, ok := q.PeekAuto(); !ok || upcoming.ID != "4" {
		t.Fatal("adding to the queue displaced the song selected to play next")
	}
	if !q.AdvanceAuto() || q.Index() != 1 || !q.AdvanceAuto() || q.Index() != source+1 {
		t.Fatal("natural playback did not follow the edited shuffled order")
	}
	playing := q.Index()
	order := q.PlaybackOrder()
	if sfChangeShuffleOrder(q, 2, -1, playing, playing, -1) ||
		!sfChangeShuffleOrder(q, 5, -1, playing, order[5], -1) {
		t.Fatal("shuffle removal did not protect the current occurrence")
	}
	q.SetShuffle(false)
	tracks := q.Tracks()
	for row, id := range []string{"1", "4", "2", "2", "3"} {
		if tracks[row].ID != id {
			t.Fatal("leaving Shuffle changed the base collection order")
		}
	}
}

func TestSFQueueEditsAtAudioBoundary(t *testing.T) {
	original := engineQ
	t.Cleanup(func() { engineQ = original })
	near := sfQueuePlaybackTiming{nearBoundary: true}
	reset := func(shuffle bool) {
		engineQ = queue.New()
		sfLoadCollection(engineQ, []deezer.Track{{ID: "1"}, {ID: "2"}, {ID: "3"}}, 0, shuffle)
	}
	for _, shuffle := range []bool{false, true} {
		reset(shuffle)
		clears := 0
		clear := func() { clears++ }
		next, _ := engineQ.PeekAuto()
		appendTrack := func(q *queue.Queue) bool {
			q.AppendInPlaybackOrder(deezer.Track{ID: "4"})
			return true
		}
		if got := sfCommitQueueEdit(0, near, appendTrack, clear); got != sfQueueEditOK || clears != 0 {
			t.Fatalf("shuffle=%v: append holding the successor = %d, clears=%d", shuffle, got, clears)
		}
		if got, _ := engineQ.PeekAuto(); got.ID != next.ID {
			t.Fatalf("shuffle=%v: append displaced prepared track %s", shuffle, next.ID)
		}
		playNext := func(q *queue.Queue) bool {
			q.InsertAfterCurrent(deezer.Track{ID: "5"})
			return true
		}
		if got := sfCommitQueueEdit(0, near, playNext, clear); got != sfQueueEditDeferred || clears != 0 || engineQ.Len() != 4 {
			t.Fatalf("shuffle=%v: Play next during handoff = %d; edited before commit", shuffle, got)
		}
		if !engineQ.AdvanceAuto() {
			t.Fatal("the prepared track did not advance")
		}
		playing, _ := engineQ.Current()
		if playing.ID != next.ID {
			t.Fatal("the deferred edit changed the audible successor")
		}
		if got := sfCommitQueueEdit(0, sfQueuePlaybackTiming{}, playNext, clear); got != sfQueueEditDeferred {
			t.Fatalf("stale playback index was accepted: %d", got)
		}
		if got := sfCommitQueueEdit(engineQ.Index(), sfQueuePlaybackTiming{}, playNext, clear); got != sfQueueEditOK || clears != 1 || engineQ.Len() != 5 {
			t.Fatalf("retry = %d, clears=%d, tracks=%d", got, clears, engineQ.Len())
		}
		if got, _ := engineQ.PeekAuto(); got.ID != "5" {
			t.Fatalf("retry queued %s instead of the requested song", got.ID)
		}
	}
	reset(false)
	engineQ.SetIndex(2)
	if got := sfCommitQueueEdit(2, near, func(q *queue.Queue) bool {
		q.InsertAfterCurrent(deezer.Track{ID: "4"})
		return true
	}, func() {}); got != sfQueueEditOK {
		t.Fatalf("a final track with no old successor rejected Play next: %d", got)
	}
}
