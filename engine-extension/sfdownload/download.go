// SPDX-License-Identifier: AGPL-3.0-only
// Transport guards for explicit encrypted offline downloads.
package sfdownload

import (
	"context"
	"errors"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"
)

const MaxBytes int64 = 256 << 20

// A resolver-produced signed URL is used only against known service media hosts.
// Never append account credentials or follow an arbitrary redirect.
func SafeURL(raw string) bool {
	u, e := url.Parse(raw)
	if e != nil || u.Scheme != "https" || u.User != nil || u.Fragment != "" || (u.Port() != "" && u.Port() != "443") {
		return false
	}
	h := strings.ToLower(u.Hostname())
	return h == "dzcdn.net" || strings.HasSuffix(h, ".dzcdn.net") || h == "deezer.com" || strings.HasSuffix(h, ".deezer.com")
}

func Open(ctx context.Context, raw string) (io.ReadCloser, int64, error) {
	if !SafeURL(raw) {
		return nil, 0, errors.New("unapproved media host")
	}
	req, e := http.NewRequestWithContext(ctx, http.MethodGet, raw, nil)
	if e != nil {
		return nil, 0, e
	}
	req.Header.Set("Accept-Encoding", "identity")
	tr := http.DefaultTransport.(*http.Transport).Clone()
	tr.Proxy = nil
	tr.DisableCompression = true
	tr.ResponseHeaderTimeout = 20 * time.Second
	client := &http.Client{Transport: tr, Timeout: 6 * time.Minute, CheckRedirect: func(r *http.Request, via []*http.Request) error {
		if len(via) > 3 || !SafeURL(r.URL.String()) {
			return http.ErrUseLastResponse
		}
		r.Header.Del("Referer")
		return nil
	}}
	r, e := client.Do(req)
	if e != nil {
		tr.CloseIdleConnections()
		return nil, 0, e
	}
	if r.StatusCode != 200 || r.ContentLength <= 0 || r.ContentLength > MaxBytes || r.Uncompressed || r.Header.Get("Content-Range") != "" || (r.Header.Get("Content-Encoding") != "" && r.Header.Get("Content-Encoding") != "identity") {
		r.Body.Close()
		tr.CloseIdleConnections()
		return nil, 0, errors.New("invalid complete media response")
	}
	return &body{ReadCloser: r.Body, transport: tr}, r.ContentLength, nil
}

type body struct {
	io.ReadCloser
	transport *http.Transport
}

func (b *body) Close() error { e := b.ReadCloser.Close(); b.transport.CloseIdleConnections(); return e }

// ExactReader produces clean EOF ONLY after receiving exactly the declared
// number of bytes; the offline cache discards its temporary write on other errors.
// Cancellation is also checked after the final underlying read.
type ExactReader struct {
	Ctx       context.Context
	Src       io.Reader
	Remaining int64
}

func (r *ExactReader) Read(p []byte) (int, error) {
	if e := r.Ctx.Err(); e != nil {
		return 0, e
	}
	if r.Remaining < 0 || r.Remaining > MaxBytes {
		return 0, errors.New("invalid remaining size")
	}
	if len(p) == 0 {
		return 0, nil
	}
	if r.Remaining == 0 {
		var extra [1]byte
		n, e := r.Src.Read(extra[:])
		if x := r.Ctx.Err(); x != nil {
			return 0, x
		}
		if n != 0 {
			return 0, errors.New("oversized media")
		}
		if e == io.EOF {
			return 0, io.EOF
		}
		return 0, e
	}
	if int64(len(p)) > r.Remaining {
		p = p[:int(r.Remaining)]
	}
	n, e := r.Src.Read(p)
	r.Remaining -= int64(n)
	if x := r.Ctx.Err(); x != nil {
		return n, x
	}
	if e == io.EOF && r.Remaining != 0 {
		return n, io.ErrUnexpectedEOF
	}
	return n, e
}
