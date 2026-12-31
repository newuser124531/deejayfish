// SPDX-License-Identifier: AGPL-3.0-only
package audio

import (
	"bytes"
	"fmt"
	"net/http"
	"net/http/httptest"
	"sync/atomic"
	"testing"
	"time"

	"github.com/Cycl0o0/OpenDeezer/v3/internal/deezer"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/sfnetwork"
)

func TestSFStreamContinuesAtSameOffsetAfterHandoff(t *testing.T) {
	body := bytes.Repeat([]byte("synthetic stream "), 8192)
	const split = 32001
	started := make(chan struct{})
	var requests atomic.Int32
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		w.Header().Set("ETag", `"same-stream"`)
		if requests.Add(1) == 1 {
			w.Header().Set("Content-Length", fmt.Sprint(len(body)))
			w.Write(body[:split])
			w.(http.Flusher).Flush()
			close(started)
			<-req.Context().Done()
			return
		}
		if req.Header.Get("Range") != fmt.Sprintf("bytes=%d-", split) ||
			req.Header.Get("If-Range") != `"same-stream"` {
			t.Errorf("unexpected resume request: %s, %s", req.Header.Get("Range"), req.Header.Get("If-Range"))
			w.WriteHeader(http.StatusRequestedRangeNotSatisfiable)
			return
		}
		w.Header().Set("Content-Range", fmt.Sprintf("bytes %d-%d/%d", split, len(body)-1, len(body)))
		w.WriteHeader(http.StatusPartialContent)
		w.Write(body[split:])
	}))
	defer server.Close()
	s := newSource(&deezer.StreamPlan{CDNURL: server.URL, TrackID: "fixture", Format: "MP3"}, 10000)
	defer s.kill()
	finished := make(chan struct{})
	go func() {
		s.download()
		close(finished)
	}()
	select {
	case <-started:
	case <-time.After(3 * time.Second):
		t.Fatal("first response did not start")
	}
	// Wait until the stream has consumed the flushed data before Wi-Fi drops.
	deadline := time.Now().Add(3 * time.Second)
	for {
		s.sb.mu.Lock()
		buffered := len(s.sb.buf)
		s.sb.mu.Unlock()
		if buffered == split {
			break
		}
		if time.Now().After(deadline) {
			t.Fatalf("buffered %d bytes before handoff, want %d", buffered, split)
		}
		time.Sleep(time.Millisecond)
	}
	sfnetwork.Change(true)
	select {
	case <-finished:
	case <-time.After(3 * time.Second):
		t.Fatal("handoff did not unblock the download")
	}
	if got := drainStreamBuffer(s.sb); !bytes.Equal(got, body) || requests.Load() != 2 {
		t.Fatalf("handoff yielded %d bytes in %d requests, want %d in two", len(got), requests.Load(), len(body))
	}
}
