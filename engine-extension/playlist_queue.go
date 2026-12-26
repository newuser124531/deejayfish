// SPDX-License-Identifier: AGPL-3.0-only
package main

/*
#include <stdlib.h>
*/
import "C"

import (
	"encoding/json"
	"sync/atomic"

	"github.com/Cycl0o0/OpenDeezer/v3/internal/audio"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/deezer"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/queue"
)

var sfQueueStarting atomic.Bool

const (
	sfQueueEditInvalid = iota
	sfQueueEditOK
	sfQueueEditDeferred
)

// sfPlaySelection advances past unavailable tracks only when asked to start or
// advance a shuffled collection. A connection error belongs to the whole
// request. Keep the candidate queue private until a track actually starts.
func sfPlaySelection(selection *queue.Queue, skipUnavailable bool, play func(deezer.Track) error) bool {
	for attempt := 0; attempt < selection.Len() && attempt <= maxUnavailableSkips; attempt++ {
		track, ok := selection.Current()
		if !ok {
			return false
		}
		err := play(track)
		if err == nil {
			return true
		}
		if !skipUnavailable || !deezer.IsUnavailable(err) || !selection.Next() {
			return false
		}
	}
	return false
}

func sfStartSelection(selection *queue.Queue, skipUnavailable bool, repeat queue.Repeat, seq uint64) C.int {
	c, p := curClient(), curPlayer()
	if c == nil || p == nil {
		return 0
	}
	clearEnginePreload()
	if !sfPlaySelection(selection, skipUnavailable, func(track deezer.Track) error {
		return engineStart(c, p, track, seq, true)
	}) {
		return 0
	}
	selection.SetRepeat(repeat)
	track, _ := selection.Current()
	queueMu.Lock()
	engineQ = selection
	queueMu.Unlock()
	go func(id string) { _ = c.NowPlaying(id) }(track.ID)
	notifyControlState()
	return 1
}

//export SFStartQueue
func SFStartQueue(payload *C.char, start, shuffle C.int) C.int {
	tracks, err := queueTracksFromJSON(C.GoString(payload))
	if err != nil || len(tracks) == 0 || len(tracks) > 10000 || start < 0 || int(start) >= len(tracks) {
		return 0
	}
	if !sfQueueStarting.CompareAndSwap(false, true) {
		return 0
	}
	defer sfQueueStarting.Store(false)
	seq := nextPlaySeq()
	queueMu.Lock()
	selection := engineQ.Clone()
	queueMu.Unlock()
	repeat := selection.Repeat()
	sfLoadCollection(selection, tracks, int(start), shuffle != 0)
	return sfStartSelection(selection, shuffle != 0, repeat, seq)
}

func sfLoadCollection(selection *queue.Queue, tracks []deezer.Track, start int, shuffle bool) {
	// During an initial shuffle search, don't wrap or repeat unavailable rows.
	selection.SetRepeat(queue.RepeatOff)
	selection.SetShuffle(false)
	selection.Set(tracks, start)
	selection.SetShuffle(shuffle)
}

//export SFPlayQueueRow
func SFPlayQueueRow(row C.int) C.int {
	return sfNavigateQueue(int(row), 0)
}

//export SFStepQueue
func SFStepQueue(direction C.int) C.int {
	return sfNavigateQueue(-1, int(direction))
}

func sfNavigateQueue(row, step int) C.int {
	if !sfQueueStarting.CompareAndSwap(false, true) {
		return 0
	}
	defer sfQueueStarting.Store(false)
	seq := nextPlaySeq()
	queueMu.Lock()
	selection := engineQ.Clone()
	queueMu.Unlock()
	switch {
	case step > 0:
		if !selection.Next() {
			return 0
		}
	case step < 0:
		if !selection.Prev() {
			return 0
		}
	default:
		if row < 0 || row >= selection.Len() {
			return 0
		}
		selection.SetIndex(row)
	}
	return sfStartSelection(selection, step > 0, selection.Repeat(), seq)
}

//export SFEnqueue
func SFEnqueue(payload *C.char, playing, playNext C.int) C.int {
	tracks, err := queueTracksFromJSON(C.GoString(payload))
	if err != nil || len(tracks) == 0 {
		return 0
	}
	return sfEditPlaybackQueue(int(playing), func(q *queue.Queue) bool {
		if q.Len()+len(tracks) > 10000 {
			return false
		}
		if playNext != 0 {
			q.InsertAfterCurrent(tracks...)
		} else {
			q.AppendInPlaybackOrder(tracks...)
		}
		return true
	})
}

//export SFEditShuffledQueue
func SFEditShuffledQueue(from, to, playing, source, target C.int) C.int {
	return sfEditPlaybackQueue(int(playing), func(q *queue.Queue) bool {
		return sfChangeShuffleOrder(q, int(from), int(to), int(playing), int(source), int(target))
	})
}

func sfChangeShuffleOrder(q *queue.Queue, from, to, playing, source, target int) bool {
	order := q.PlaybackOrder()
	if playing < 0 || q.Index() != playing || source < 0 || source == playing ||
		from < 0 || from >= len(order) || order[from] != source {
		return false
	}
	if to == -1 {
		return q.Remove(source)
	}
	if to < 0 || to >= len(order) || order[to] != target {
		return false
	}
	return q.MovePlaybackRow(from, to)
}

// Use the same handoff lock order as the preloader. A change which leaves the
// successor alone can keep its armed audio and be applied at the end of a song.
func sfEditPlaybackQueue(playing int, edit func(*queue.Queue) bool) C.int {
	p := curPlayer()
	preloadMu.Lock()
	queueMu.Lock()
	result := sfCommitQueueEdit(playing, sfQueueTiming(p), edit, func() { clearEnginePreloadLocked(p) })
	queueMu.Unlock()
	preloadMu.Unlock()
	if result == sfQueueEditOK {
		notifyControlState()
	}
	return C.int(result)
}

type sfQueuePlaybackTiming struct {
	unaligned, nearBoundary bool
}

func sfQueueTiming(p *audio.Player) sfQueuePlaybackTiming {
	if p == nil || p.State() != audio.Playing {
		return sfQueuePlaybackTiming{}
	}
	duration := p.DurationMS()
	return sfQueuePlaybackTiming{
		unaligned:    p.PreloadTarget() == 0,
		nearBoundary: p.QueueHandoffStarted() || (duration > 0 && duration-p.PositionMS() <= min(3000, duration/2)),
	}
}

// Caller holds queueMu and preloadMu. The cursor is an occurrence index, so
// identical songs never stand in for one another when a deferred edit retries.
func sfCommitQueueEdit(playing int, timing sfQueuePlaybackTiming, edit func(*queue.Queue) bool, clearPreload func()) int {
	if playing < 0 || engineQ.Len() == 0 {
		return sfQueueEditInvalid
	}
	if sfQueueStarting.Load() || engineQ.Index() != playing || timing.unaligned {
		return sfQueueEditDeferred
	}
	oldNext, hadNext := engineQ.PeekAuto()
	candidate := engineQ.Clone()
	if !edit(candidate) {
		return sfQueueEditInvalid
	}
	next, hasNext := candidate.PeekAuto()
	successorChanged := hadNext != hasNext || (hadNext && oldNext.ID != next.ID)
	// When the old successor may already be reaching the audio sink, let it
	// play. The UI will retry against the new current song automatically.
	if successorChanged && hadNext && timing.nearBoundary {
		return sfQueueEditDeferred
	}
	engineQ = candidate
	if successorChanged {
		clearPreload()
	}
	return sfQueueEditOK
}

//export SFReplaceQueue
func SFReplaceQueue(payload *C.char, row, playing C.int) C.int {
	tracks, err := queueTracksFromJSON(C.GoString(payload))
	if err != nil || row < 0 || int(row) >= len(tracks) {
		return 0
	}
	return sfEditPlaybackQueue(int(playing), func(q *queue.Queue) bool {
		q.Set(tracks, int(row))
		return true
	})
}

//export SFQueueOrderJSON
func SFQueueOrderJSON() *C.char {
	queueMu.Lock()
	order := engineQ.PlaybackOrder()
	queueMu.Unlock()
	value, _ := json.Marshal(order)
	return C.CString(string(value))
}
