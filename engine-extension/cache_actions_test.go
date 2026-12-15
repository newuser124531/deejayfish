package mediacache

import (
	"os"
	"path/filepath"
	"testing"
)

func TestSFRemoveOnlySelectedTracks(t *testing.T) {
	dir := t.TempDir()
	c, err := New(dir, 1000000)
	if err != nil {
		t.Fatal(err)
	}
	sfRegister(c)
	for _, key := range []string{"12.FLAC", "12.MP3_320", "123.FLAC"} {
		w, e := c.Put(key)
		if e != nil {
			t.Fatal(e)
		}
		if _, e = w.Write([]byte("test bytes")); e != nil {
			t.Fatal(e)
		}
		if e = w.Close(); e != nil {
			t.Fatal(e)
		}
	}
	if e := SailfishRemoveTracks(dir, []string{"../123"}); e == nil {
		t.Fatal("bad id accepted")
	}
	if e := SailfishRemoveTracks(dir, []string{"12"}); e != nil {
		t.Fatal(e)
	}
	if _, _, hit := c.Get("12.FLAC"); hit {
		t.Fatal("removed entry retained")
	}
	if r, _, hit := c.Get("123.FLAC"); !hit {
		t.Fatal("unrelated entry lost")
	} else {
		r.Close()
	}
	if n, _ := c.Stats(); n != 1 {
		t.Fatal(n)
	}
	if _, e := os.Stat(filepath.Join(dir, "index.json")); e != nil {
		t.Fatal(e)
	}
}

func TestSFPinnedSurvivesEviction(t *testing.T) {
	dir := t.TempDir()
	if err := SailfishSetPins(dir, []string{"12"}); err != nil {
		t.Fatal(err)
	}
	c, err := New(dir, 1024)
	if err != nil {
		t.Fatal(err)
	}
	for _, key := range []string{"12.FLAC", "123.FLAC", "456.FLAC"} {
		w, e := c.Put(key)
		if e != nil {
			t.Fatal(e)
		}
		if _, e = w.Write(make([]byte, 700)); e != nil {
			t.Fatal(e)
		}
		if e = w.Close(); e != nil {
			t.Fatal(e)
		}
	}
	if r, _, ok := c.Get("12.FLAC"); !ok {
		t.Fatal("pinned download evicted")
	} else {
		r.Close()
	}
	if e := SailfishRemoveTracks(dir, []string{"12"}); e != nil {
		t.Fatal(e)
	}
	if r, _, ok := c.Get("12.FLAC"); ok {
		r.Close()
		t.Fatal("explicit removal did not remove pin's file")
	}
}
