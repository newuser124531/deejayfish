// SPDX-License-Identifier: AGPL-3.0-only
package mediacache

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
)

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
