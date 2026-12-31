// SPDX-License-Identifier: AGPL-3.0-only
package deezer

import (
	"net"
	"net/http"
	"testing"
)

type sfHandoffTransport func(*http.Request) (*http.Response, error)

func (f sfHandoffTransport) RoundTrip(req *http.Request) (*http.Response, error) {
	return f(req)
}

func TestSFTrackLookupNetworkFailureDoesNotTryPreview(t *testing.T) {
	c := New("")
	c.apiToken = "fixture"
	var requests int
	c.http.Transport = sfHandoffTransport(func(req *http.Request) (*http.Response, error) {
		requests++
		if req.URL.Query().Get("method") != "song.getData" {
			t.Errorf("unexpected request after track lookup failed: %s", req.URL.Path)
		}
		return nil, &net.DNSError{Err: "simulated missing route"}
	})
	plan, err := c.PrepareStream("123")
	if plan != nil || !IsNoNetwork(err) || IsUnavailable(err) || requests != 1 {
		t.Fatalf("failed lookup yielded plan=%v, error=%v, requests=%d", plan, err, requests)
	}
}
