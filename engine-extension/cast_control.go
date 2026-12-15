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
	"github.com/Cycl0o0/OpenDeezer/v3/internal/sfcast"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/sfdownload"
	"strconv"
	"sync"
	"time"
)

var sfCast struct {
	sync.Mutex
	ctx     context.Context
	cancel  context.CancelFunc
	session *sfcast.Session
}

func castResult(v interface{}) *C.char {
	b, e := json.Marshal(v)
	if e != nil {
		return castFailure()
	}
	return C.CString(string(b))
}
func castFailure() *C.char {
	return C.CString(`{"error":"Cast failed: check receiver, certificate, network and playback eligibility"}`)
}

//export SFCastProbe
func SFCastProbe(address *C.char) *C.char {
	p, e := sfcast.Probe(C.GoString(address))
	if e != nil {
		return castFailure()
	}
	return castResult(map[string]string{"fingerprint": p})
}

//export SFCastBegin
func SFCastBegin() C.int {
	sfCast.Lock()
	defer sfCast.Unlock()
	if sfCast.ctx != nil || sfCast.session != nil {
		return 0
	}
	sfCast.ctx, sfCast.cancel = context.WithCancel(context.Background())
	return 1
}

//export SFCastAbort
func SFCastAbort() {
	sfCast.Lock()
	defer sfCast.Unlock()
	if sfCast.cancel != nil {
		sfCast.cancel()
	}
	if sfCast.session != nil {
		sfCast.session.Abort()
	}
}

//export SFCastStop
func SFCastStop() {
	sfCast.Lock()
	s := sfCast.session
	if sfCast.cancel != nil {
		sfCast.cancel()
	}
	sfCast.session = nil
	sfCast.ctx = nil
	sfCast.cancel = nil
	sfCast.Unlock()
	if s != nil {
		s.Close()
	}
}

// Retrieve only the requested entitled online track, with a separate client.
// No offline cache, credentials to the receiver, or decrypted file output.
func castTrack(ctx context.Context, session, uid, id string, quality int) (*deezer.Client, *sfcast.Buffer, string, bool) {
	n, e := strconv.ParseUint(id, 10, 64)
	if e != nil || n == 0 || strconv.FormatUint(n, 10) != id || quality < 0 || quality > 2 {
		return nil, nil, "", false
	}
	c := deezer.NewSailfish(session)
	if c.Login() != nil || c.UserID() != uid || !c.Account().Premium || ctx.Err() != nil {
		return nil, nil, "", false
	}
	c.SetQuality(quality)
	plan, e := c.PrepareStream(id)
	if e != nil || ctx.Err() != nil || plan == nil || plan.TrackID != id || !plan.Encrypted || plan.Preview || !sfdownload.SafeURL(plan.CDNURL) {
		return nil, nil, "", false
	}
	mime := "audio/mpeg"
	switch plan.Format {
	case "MP3_128", "MP3_320":
	case "FLAC":
		mime = "audio/flac"
	default:
		return nil, nil, "", false
	}
	plan.Refresh = nil
	var data sfcast.Buffer
	if deezer.DownloadTrackContext(ctx, plan, &data) != nil || ctx.Err() != nil {
		return nil, nil, "", false
	}
	return c, &data, mime, true
}
func castStart(session, expected, track, address, pin *C.char, quality C.int, position C.double, dlna bool) *C.char {
	sfCast.Lock()
	parent := sfCast.ctx
	sfCast.Unlock()
	if parent == nil || parent.Err() != nil {
		return castFailure()
	}
	ctx, cancel := context.WithTimeout(parent, 90*time.Second)
	defer cancel()
	success := false
	defer func() {
		if !success {
			SFCastStop()
		}
	}()
	addr := C.GoString(address)
	fingerprint := ""
	if !dlna {
		fingerprint = C.GoString(pin)
	}
	if !dlna && sfcast.VerifyPeer(addr, fingerprint) != nil {
		return castFailure()
	}
	id := C.GoString(track)
	c, data, mime, ok := castTrack(ctx, C.GoString(session), C.GoString(expected), id, int(quality))
	if !ok {
		return castFailure()
	}
	var s *sfcast.Session
	var e error
	if dlna {
		s, e = sfcast.OpenDLNA(addr)
	} else {
		s, e = sfcast.Open(addr, fingerprint)
	}
	if e != nil {
		return castFailure()
	}
	sfCast.Lock()
	if ctx.Err() != nil {
		sfCast.Unlock()
		s.Close()
		return castFailure()
	}
	sfCast.session = s
	sfCast.Unlock()
	r, e := s.Load(data.Bytes(), mime, float64(position))
	if e != nil || ctx.Err() != nil {
		return castFailure()
	}
	_ = c.NowPlaying(id)
	success = true
	return castResult(r)
}

//export SFCastStart
func SFCastStart(session, expected, track, address, pin *C.char, quality C.int, position C.double) *C.char {
	return castStart(session, expected, track, address, pin, quality, position, false)
}

//export SFDLNAStart
func SFDLNAStart(session, expected, track, address *C.char, quality C.int, position C.double) *C.char {
	return castStart(session, expected, track, address, nil, quality, position, true)
}

//export SFCastNext
func SFCastNext(session, expected, track *C.char, quality C.int) *C.char {
	sfCast.Lock()
	parent, s := sfCast.ctx, sfCast.session
	sfCast.Unlock()
	if parent == nil || s == nil || parent.Err() != nil {
		return castFailure()
	}
	ctx, cancel := context.WithTimeout(parent, 90*time.Second)
	defer cancel()
	// Retire the previous HTTP endpoint immediately, without revoking the
	// authenticated session; service only one track at a time.
	if s.RetireTrack() != nil {
		return castFailure()
	}
	id := C.GoString(track)
	c, data, mime, ok := castTrack(ctx, C.GoString(session), C.GoString(expected), id, int(quality))
	if !ok {
		return castFailure()
	}
	r, e := s.Load(data.Bytes(), mime, 0)
	if e != nil || ctx.Err() != nil {
		return castFailure()
	}
	_ = c.NowPlaying(id)
	return castResult(r)
}

//export SFCastCommand
func SFCastCommand(action *C.char, position C.double) *C.char {
	sfCast.Lock()
	s := sfCast.session
	sfCast.Unlock()
	if s == nil {
		return castFailure()
	}
	r, e := s.Command(C.GoString(action), float64(position))
	if e != nil {
		SFCastStop()
		return castFailure()
	}
	return castResult(r)
}
