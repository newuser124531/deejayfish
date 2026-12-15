// SPDX-License-Identifier: AGPL-3.0-only
package main

/*
#include <stdlib.h>
*/
import "C"
import (
	"context"
	"encoding/json"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/deezer"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/mediacache"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/sfdownload"
	"io"
	"strconv"
	"sync"
	"time"
)

var sfDownloadSlot struct {
	sync.Mutex
	ctx    context.Context
	cancel context.CancelFunc
}

// Created on the GUI thread before submitting the worker, so a pause cannot
// miss the beginning of a request.
//
//export SFBeginDownload
func SFBeginDownload() C.int {
	sfDownloadSlot.Lock()
	defer sfDownloadSlot.Unlock()
	if sfDownloadSlot.ctx != nil {
		return 0
	}
	sfDownloadSlot.ctx, sfDownloadSlot.cancel = context.WithTimeout(context.Background(), 7*time.Minute)
	return 1
}

//export SFInterruptDownload
func SFInterruptDownload() {
	sfDownloadSlot.Lock()
	defer sfDownloadSlot.Unlock()
	if sfDownloadSlot.cancel != nil {
		sfDownloadSlot.cancel()
	}
}

//export SFEndDownload
func SFEndDownload() {
	sfDownloadSlot.Lock()
	defer sfDownloadSlot.Unlock()
	if sfDownloadSlot.cancel != nil {
		sfDownloadSlot.cancel()
	}
	sfDownloadSlot.ctx = nil
	sfDownloadSlot.cancel = nil
}

//export SFDownloadEncrypted
func SFDownloadEncrypted(session, expected, track *C.char, duration C.longlong, quality C.int) *C.char {
	sfDownloadSlot.Lock()
	ctx := sfDownloadSlot.ctx
	sfDownloadSlot.Unlock()
	failure := func() *C.char {
		if ctx != nil && ctx.Err() != nil {
			return C.CString(`{"error":"Download interrupted","interrupted":true}`)
		}
		return C.CString(`{"error":"Download could not be verified"}`)
	}
	if ctx == nil || ctx.Err() != nil {
		return failure()
	}
	id, uid := C.GoString(track), C.GoString(expected)
	n, e := strconv.ParseUint(id, 10, 64)
	if e != nil || n == 0 || strconv.FormatUint(n, 10) != id || quality < 0 || quality > 2 {
		return failure()
	}
	mc := curMediaCache()
	queueFailure := func() *C.char {
		if ctx.Err() != nil {
			return failure()
		}
		return C.CString(`{"error":"Account or cache unavailable","queueBlocked":true}`)
	}
	if mc == nil {
		return queueFailure()
	}
	// Separate client avoids changing streaming quality or playback state.
	c := deezer.NewSailfish(C.GoString(session))
	if c.Login() != nil || c.UserID() != uid || !c.Account().Premium || ctx.Err() != nil {
		return queueFailure()
	}
	c.SetQuality(int(quality))
	plan, e := c.PrepareStream(id)
	if e != nil || ctx.Err() != nil || plan == nil || !plan.Encrypted || plan.Preview || plan.TrackID != id {
		return failure()
	}
	switch plan.Format {
	case "MP3_128", "MP3_320", "FLAC":
	default:
		return failure()
	}
	key := id + "." + plan.Format
	result := func() *C.char {
		b, _ := json.Marshal(map[string]string{"key": key, "format": plan.Format})
		return C.CString(string(b))
	}
	if m, ok := mc.GetMeta(key); ok && m.Encrypted && !m.Preview && m.Format == plan.Format {
		if r, n, ok := mc.Get(key); ok {
			r.Close()
			if n > 0 {
				return result()
			}
		}
	}
	r, size, e := sfdownload.Open(ctx, plan.CDNURL)
	if e != nil {
		return failure()
	}
	defer r.Close()
	// Never decrypt into the offline cache. Existing cache writer owns atomic
	// commit, abort and writer locking; ExactReader prevents short-file commits.
	exact := &sfdownload.ExactReader{Ctx: ctx, Src: r, Remaining: size}
	nread, e := io.Copy(io.Discard, mc.TeeReader(key, exact))
	if e != nil || nread != size {
		return failure()
	}
	actual, nbytes, ok := mc.Get(key)
	if !ok {
		return failure()
	}
	actual.Close()
	if nbytes != size {
		return failure()
	}
	if mc.PutMeta(key, mediacache.StreamMeta{Format: plan.Format, Encrypted: true, Preview: false, GainDB: plan.GainDB, DurationMS: int64(duration)}) != nil {
		return queueFailure()
	}
	return result()
}
