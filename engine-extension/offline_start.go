// SPDX-License-Identifier: AGPL-3.0-only
package main

/*
#include <stdlib.h>
*/
import "C"

import (
	"github.com/Cycl0o0/OpenDeezer/v3/internal/audio"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/config"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/deezer"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/mediacache"
	"path/filepath"
)

// Local audio initialisation only. The frontend checks its previous paid-account
// verification before calling this entry point. No Deezer client or service is started.
//
//export SFInitCacheOnly
func SFInitCacheOnly() C.int {
	mu.Lock()
	defer mu.Unlock()
	if player != nil {
		if mediaCache != nil {
			return 1
		}
		return 0
	}
	dir, err := config.Dir()
	if err != nil {
		return 0
	}
	mb := config.LoadMedia().MediaCacheMB
	if mb <= 0 {
		return 0
	}
	mc, err := mediacache.New(filepath.Join(dir, "mediacache"), int64(mb)<<20)
	if err != nil {
		return 0
	}
	p, err := audio.NewPlayer()
	if err != nil {
		return 0
	}
	p.SetStreamCache(mc)
	p.SetOnFinish(onNaturalFinish)
	player, mediaCache = p, mc
	return 1
}

func sfCachedPlan(mc *mediacache.Cache, id, key string) (*deezer.StreamPlan, int64) {
	meta, ok := mc.GetMeta(key)
	if !ok || !meta.Encrypted || meta.Preview {
		return nil, 0
	}
	mediaID := mediacache.SailfishCachedMediaID(id, key, meta.Format)
	if mediaID == "" {
		return nil, 0
	}
	r, size, ok := mc.Get(key)
	if !ok {
		return nil, 0
	}
	r.Close()
	if size <= 0 {
		return nil, 0
	}
	return &deezer.StreamPlan{
		TrackID: mediaID, CacheKey: key, Format: meta.Format, GainDB: meta.GainDB, Encrypted: true,
	}, meta.DurationMS
}

// Explicit, complete cache entry only. No URL resolution or fallback to streaming.
//
//export SFPlayCached
func SFPlayCached(trackID, cacheKey *C.char, durationMS C.longlong) C.int {
	id, key := C.GoString(trackID), C.GoString(cacheKey)
	p, mc := curPlayer(), curMediaCache()
	if p == nil || mc == nil {
		return 0
	}
	plan, cachedDuration := sfCachedPlan(mc, id, key)
	if plan == nil {
		return 0
	}
	playSeq.Add(1)
	clearEnginePreload()
	ms := int64(durationMS)
	if ms <= 0 {
		ms = cachedDuration
	}
	noteTrackTransition(p)
	if p.Play(plan, ms) != nil {
		return 0
	}
	setCurrentTrack(deezer.Track{ID: id, DurationMS: ms})
	return 1
}
