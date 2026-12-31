// SPDX-License-Identifier: AGPL-3.0-only
package sfnetwork

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

func resetRoute(t *testing.T) {
	t.Helper()
	routes.Lock()
	routes.current = newRoute(true)
	routes.closing = false
	routes.Unlock()
	t.Cleanup(Stop)
}

func TestRouteChangeRetriesReadOnNewConnection(t *testing.T) {
	resetRoute(t)
	var requests atomic.Int32
	oldAddress := make(chan string, 1)
	stalled := make(chan struct{})
	reconnected := make(chan string, 1)
	server := httptest.NewUnstartedServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		body, err := io.ReadAll(req.Body)
		if err != nil || string(body) != "read track" {
			t.Errorf("unexpected request body: %q, %v", body, err)
		}
		if requests.Add(1) == 1 {
			fmt.Fprint(w, "partial ")
			w.(http.Flusher).Flush()
			oldAddress <- req.RemoteAddr
			close(stalled)
			<-req.Context().Done()
			return
		}
		reconnected <- req.RemoteAddr
		fmt.Fprint(w, "fresh response")
	}))
	server.EnableHTTP2 = true
	server.StartTLS()
	t.Cleanup(server.Close)
	client := server.Client()
	base := client.Transport.(*http.Transport).Clone()
	base.ForceAttemptHTTP2 = true
	client.Transport = NewTransport(base)
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, server.URL, strings.NewReader("read track"))
	if err != nil {
		t.Fatal(err)
	}
	go func() {
		select {
		case <-stalled:
			Change(true)
		case <-ctx.Done():
		}
	}()
	_, data, err := Read(client, req)
	if err != nil || string(data) != "fresh response" || requests.Load() != 2 {
		t.Fatalf("handoff read: %v, %q, %d requests", err, data, requests.Load())
	}
	if old, next := <-oldAddress, <-reconnected; old == next {
		t.Fatalf("reused a stalled connection %s", old)
	}
}

func TestShutdownUnblocksPendingRead(t *testing.T) {
	resetRoute(t)
	started := make(chan struct{})
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		close(started)
		<-req.Context().Done()
	}))
	t.Cleanup(server.Close)
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, server.URL, nil)
	if err != nil {
		t.Fatal(err)
	}
	go func() {
		select {
		case <-started:
			Stop()
		case <-ctx.Done():
		}
	}()
	if _, _, err := Read(&http.Client{}, req); !errors.Is(err, ErrClosing) {
		t.Fatalf("expected cancellation on shutdown, got %v", err)
	}
}

func TestRequestWaitsThroughOfflineInterval(t *testing.T) {
	resetRoute(t)
	Change(false)
	requested := make(chan struct{}, 1)
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		requested <- struct{}{}
		fmt.Fprint(w, "mobile route")
	}))
	t.Cleanup(server.Close)
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, server.URL, nil)
	if err != nil {
		t.Fatal(err)
	}
	go func() {
		select {
		case <-requested:
			t.Error("used an offline route")
		case <-time.After(50 * time.Millisecond):
		}
		Change(true)
	}()
	_, data, err := Read(&http.Client{}, req)
	if err != nil || string(data) != "mobile route" {
		t.Fatalf("could not use mobile route: %v, %q", err, data)
	}
}
