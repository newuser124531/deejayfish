// SPDX-License-Identifier: AGPL-3.0-only
package mediacache

import (
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
)

func validTrackID(id string) bool {
	n, err := strconv.ParseUint(id, 10, 64)
	return err == nil && n > 0 && strconv.FormatUint(n, 10) == id
}

// Keep the saved file under the library track, with a separate key for each
// replacement. The ciphertext for one media ID can never overwrite another's.
func SailfishDownloadKey(trackID, mediaID, format string) string {
	if !validTrackID(trackID) || !validTrackID(mediaID) {
		return ""
	}
	switch format {
	case "MP3_128", "MP3_320", "FLAC":
	default:
		return ""
	}
	key := trackID + "." + format
	if mediaID != trackID {
		key += "." + mediaID
	}
	return key
}

func SailfishCachedMediaID(trackID, key, format string) string {
	parts := strings.Split(key, ".")
	mediaID := trackID
	if len(parts) == 3 {
		mediaID = parts[2]
	}
	if expected := SailfishDownloadKey(trackID, mediaID, format); expected != "" && expected == key {
		return mediaID
	}
	return ""
}

// Use the most recently accessed complete replacement when ordinary playback
// has no cached copy of the original. Downloads and look-ahead share this cache.
func (c *Cache) SailfishCachedReplacement(trackID string) (key, mediaID string, meta StreamMeta) {
	if !validTrackID(trackID) {
		return "", "", StreamMeta{}
	}
	prefix := trackID + "."
	c.mu.Lock()
	defer c.mu.Unlock()
	var newest uint64
	for k, m := range c.metas {
		if !strings.HasPrefix(k, prefix) || !m.Encrypted || m.Preview {
			continue
		}
		entry, ok := c.entries[k]
		if !ok || entry.size <= 0 || (key != "" && entry.accessSeq <= newest) {
			continue
		}
		id := SailfishCachedMediaID(trackID, k, m.Format)
		if id == "" || id == trackID {
			continue
		}
		key, mediaID, meta, newest = k, id, m, entry.accessSeq
	}
	return
}

// Publish the ciphertext and its metadata together after a complete transfer.
// A cancelled transfer, truncated response or busy writer leaves prior data intact.
func (c *Cache) SailfishStoreDownload(ctx context.Context, key string, meta StreamMeta, src io.Reader, size int64) error {
	if !meta.Encrypted || meta.Preview || size <= 0 {
		return errors.New("mediacache: invalid offline download")
	}
	if err := ctx.Err(); err != nil {
		return err
	}
	w, err := c.Put(key)
	if err != nil {
		return err
	}
	writer := w.(*putWriter)
	defer func() {
		if !writer.closed {
			writer.abort = true
			_ = writer.Close()
		}
	}()
	if n, err := io.Copy(writer, src); err != nil || n != size {
		if err != nil {
			return err
		}
		return io.ErrUnexpectedEOF
	}
	if err := ctx.Err(); err != nil {
		return err
	}
	writer.meta = &meta
	return writer.Close()
}

// Register the actual cache object when upstream constructs it. Do not open a
// second cache or rewrite its index independently while the player owns it.
var sfCaches = struct {
	sync.Mutex
	byPath map[string]*Cache
}{byPath: make(map[string]*Cache)}

func sfRegister(c *Cache) {
	sfCaches.Lock()
	defer sfCaches.Unlock()
	path := filepath.Clean(c.dir)
	if previous, exists := sfCaches.byPath[path]; exists && previous != c {
		// Two cache owners for one directory: fail closed.
		sfCaches.byPath[path] = nil
		return
	}
	sfCaches.byPath[path] = c
}
func SailfishRemoveTracks(dir string, ids []string) error {
	if len(ids) == 0 || len(ids) > 10000 {
		return fmt.Errorf("invalid selection")
	}
	wanted := map[string]bool{}
	for _, id := range ids {
		n, e := strconv.ParseUint(id, 10, 64)
		if e != nil || n == 0 || strconv.FormatUint(n, 10) != id {
			return fmt.Errorf("invalid track")
		}
		wanted[id] = true
	}
	sfCaches.Lock()
	c := sfCaches.byPath[filepath.Clean(dir)]
	sfCaches.Unlock()
	if c == nil {
		return fmt.Errorf("cache not initialised")
	}
	matches := func(k string) bool { return wanted[strings.SplitN(k, ".", 2)[0]] }
	c.mu.Lock()
	defer c.mu.Unlock()
	for k := range c.writing {
		if matches(k) {
			return fmt.Errorf("track download still active")
		}
	}
	defer c.saveIndexLocked()
	for k, e := range c.entries {
		if !matches(k) {
			continue
		}
		if filepath.Clean(filepath.Dir(e.path)) != filepath.Clean(c.dir) {
			return fmt.Errorf("invalid cache entry path")
		}
		if err := removeFile(e.path); err != nil && !errors.Is(err, os.ErrNotExist) {
			return fmt.Errorf("could not remove cached track")
		}
		c.total -= e.size
		delete(c.entries, k)
		delete(c.metas, k)
	}
	for k := range c.metas {
		if matches(k) {
			delete(c.metas, k)
		}
	}
	return nil
}

// Pins belong to explicit downloads, not ordinary streams. Set before opening
// the cache and protect the entire track ID (including alternate formats).
var sfPins = struct {
	sync.RWMutex
	byPath map[string]map[string]bool
}{byPath: make(map[string]map[string]bool)}

func SailfishSetPins(dir string, ids []string) error {
	if len(ids) > 100000 {
		return fmt.Errorf("too many pins")
	}
	m := map[string]bool{}
	for _, id := range ids {
		n, e := strconv.ParseUint(id, 10, 64)
		if e != nil || n == 0 || strconv.FormatUint(n, 10) != id {
			return fmt.Errorf("invalid pin")
		}
		m[id] = true
	}
	sfPins.Lock()
	sfPins.byPath[filepath.Clean(dir)] = m
	sfPins.Unlock()
	return nil
}
func sfIsPinned(c *Cache, key string) bool {
	sfPins.RLock()
	defer sfPins.RUnlock()
	return sfPins.byPath[filepath.Clean(c.dir)][strings.SplitN(key, ".", 2)[0]]
}
