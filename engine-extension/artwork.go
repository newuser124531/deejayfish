// SPDX-License-Identifier: AGPL-3.0-only
package main

/*
#include <stdlib.h>
*/
import "C"
import (
	"bytes"
	"crypto/sha256"
	"fmt"
	"image"
	_ "image/jpeg"
	_ "image/png"
	"io"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"time"
)

func sfArtworkURL(s string) bool {
	u, e := url.Parse(s)
	if e != nil || u.Scheme != "https" || u.User != nil || (u.Port() != "" && u.Port() != "443") {
		return false
	}
	h := strings.ToLower(u.Hostname())
	return h == "deezer.com" || strings.HasSuffix(h, ".deezer.com") || h == "dzcdn.net" || strings.HasSuffix(h, ".dzcdn.net")
}

//export SFCacheArtwork
func SFCacheArtwork(dir, raw *C.char) C.int {
	root, s := C.GoString(dir), C.GoString(raw)
	if !filepath.IsAbs(root) || root == "/" || !sfArtworkURL(s) {
		return 0
	}
	cache := filepath.Join(root, "artwork")
	if os.MkdirAll(cache, 0700) != nil {
		return 0
	}
	st, e := os.Lstat(cache)
	if e != nil || !st.IsDir() || st.Mode()&os.ModeSymlink != 0 {
		return 0
	}
	dst := filepath.Join(cache, fmt.Sprintf("%x", sha256.Sum256([]byte(s))))
	if f, e := os.Lstat(dst); e == nil && f.Mode().IsRegular() && f.Size() > 0 && f.Size() <= 4<<20 {
		return 1
	}
	client := &http.Client{Timeout: 10 * time.Second, CheckRedirect: func(r *http.Request, via []*http.Request) error {
		if len(via) >= 3 || !sfArtworkURL(r.URL.String()) {
			return http.ErrUseLastResponse
		}
		return nil
	}}
	r, e := client.Get(s)
	if e != nil {
		return 0
	}
	defer r.Body.Close()
	if r.StatusCode != 200 {
		return 0
	}
	b, e := io.ReadAll(io.LimitReader(r.Body, (4<<20)+1))
	if e != nil || len(b) > 4<<20 {
		return 0
	}
	cfg, _, e := image.DecodeConfig(bytes.NewReader(b))
	if e != nil || cfg.Width < 1 || cfg.Height < 1 || cfg.Width > 4096 || cfg.Height > 4096 {
		return 0
	}
	f, e := os.CreateTemp(cache, ".cover-")
	if e != nil {
		return 0
	}
	defer os.Remove(f.Name())
	_, e = f.Write(b)
	ce := f.Close()
	if e != nil || ce != nil || os.Rename(f.Name(), dst) != nil {
		return 0
	}
	return 1
}
