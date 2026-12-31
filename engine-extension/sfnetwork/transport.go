// SPDX-License-Identifier: AGPL-3.0-only
package sfnetwork

import (
	"context"
	"errors"
	"io"
	"net/http"
	"sync"
	"time"
)

var (
	ErrRouteChanged = errors.New("network route changed")
	ErrClosing      = errors.New("network shutting down")
)

type route struct {
	ctx    context.Context
	cancel context.CancelCauseFunc
	online bool
}

func newRoute(online bool) *route {
	ctx, cancel := context.WithCancelCause(context.Background())
	return &route{ctx: ctx, cancel: cancel, online: online}
}

var routes = struct {
	sync.Mutex
	current *route
	closing bool
}{current: newRoute(true)}

// Change also covers handoffs for which the device stays online.
func Change(online bool) {
	routes.Lock()
	defer routes.Unlock()
	if !routes.closing {
		routes.current.cancel(ErrRouteChanged)
		routes.current = newRoute(online)
	}
}

func Stop() {
	routes.Lock()
	defer routes.Unlock()
	routes.closing = true
	routes.current.cancel(ErrClosing)
}

func activeRoute(ctx context.Context) (*route, error) {
	wait, cancel := context.WithTimeout(ctx, 3*time.Second)
	defer cancel()
	for {
		routes.Lock()
		current, closing := routes.current, routes.closing
		routes.Unlock()
		if closing {
			return nil, ErrClosing
		}
		if current.online {
			return current, nil
		}
		select {
		case <-current.ctx.Done():
		case <-wait.Done():
			if err := ctx.Err(); err != nil {
				return nil, err
			}
			// Qt can lag the actual route. After a brief grace period,
			// let the network stack decide whether a connection works.
			routes.Lock()
			current = routes.current
			routes.Unlock()
			return current, context.Cause(current.ctx)
		}
	}
}

// Transport retires pooled sockets on a handoff and cancels only requests
// using this transport. Callers opt in for media and read-only service calls.
type Transport struct {
	base *http.Transport
	mu   sync.Mutex
	pool *http.Transport
	on   *route
}

func NewTransport(base *http.Transport) *Transport {
	return &Transport{base: base}
}

func (t *Transport) RoundTrip(req *http.Request) (*http.Response, error) {
	current, err := activeRoute(req.Context())
	if err != nil {
		closeRequestBody(req)
		return nil, err
	}
	t.mu.Lock()
	if cause := context.Cause(current.ctx); cause != nil {
		t.mu.Unlock()
		closeRequestBody(req)
		return nil, cause
	}
	if t.on != current {
		if t.pool != nil {
			t.pool.CloseIdleConnections()
		}
		t.pool, t.on = t.base.Clone(), current
	}
	pool := t.pool
	t.mu.Unlock()

	ctx, cancel := context.WithCancelCause(req.Context())
	stop := context.AfterFunc(current.ctx, func() { cancel(context.Cause(current.ctx)) })
	finish := func() {
		stop()
		cancel(nil)
	}
	response, err := pool.RoundTrip(req.WithContext(ctx))
	if err != nil {
		err = routeError(ctx, err)
		finish()
		return nil, err
	}
	response.Body = &routeBody{ReadCloser: response.Body, ctx: ctx, finish: finish}
	return response, nil
}

func closeRequestBody(req *http.Request) {
	if req.Body != nil {
		req.Body.Close()
	}
}

func routeError(ctx context.Context, err error) error {
	if cause := context.Cause(ctx); cause == ErrRouteChanged || cause == ErrClosing {
		return cause
	}
	return err
}

type routeBody struct {
	io.ReadCloser
	ctx    context.Context
	finish func()
}

func (b *routeBody) Read(p []byte) (int, error) {
	n, err := b.ReadCloser.Read(p)
	if err != nil && err != io.EOF {
		err = routeError(b.ctx, err)
	}
	return n, err
}

func (b *routeBody) Close() error {
	err := b.ReadCloser.Close()
	b.finish()
	return err
}

var apiTransport = NewTransport(http.DefaultTransport.(*http.Transport))

// Read retries a single interrupted read-only API operation. The request
// body must be reproducible. No caller uses this for a library write.
func Read(client *http.Client, req *http.Request) (*http.Response, []byte, error) {
	local := *client
	if local.Transport == nil {
		local.Transport = apiTransport
	}
	response, body, err := readOnce(&local, req)
	if !errors.Is(err, ErrRouteChanged) || req.Context().Err() != nil {
		return response, body, err
	}
	retry := req.Clone(req.Context())
	if req.Body != nil && req.Body != http.NoBody {
		if req.GetBody == nil {
			return response, body, err
		}
		retry.Body, err = req.GetBody()
		if err != nil {
			return nil, nil, err
		}
	}
	return readOnce(&local, retry)
}

func readOnce(client *http.Client, req *http.Request) (*http.Response, []byte, error) {
	response, err := client.Do(req)
	if err != nil {
		return nil, nil, err
	}
	defer response.Body.Close()
	body, err := io.ReadAll(response.Body)
	return response, body, err
}
