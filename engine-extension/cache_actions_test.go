package mediacache

import (
	"context"
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestSFRemoveOnlySelectedTracks(t *testing.T) {
	dir := t.TempDir()
	c, err := New(dir, 1000000)
	if err != nil {
		t.Fatal(err)
	}
	sfRegister(c)
	for _, key := range []string{"12.FLAC", "12.MP3_320", "12.FLAC.123", "123.FLAC"} {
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
	if _, _, hit := c.Get("12.FLAC.123"); hit {
		t.Fatal("replacement retained after removing the library track")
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
	for _, key := range []string{"12.FLAC.123", "123.FLAC", "456.FLAC"} {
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
	if r, _, ok := c.Get("12.FLAC.123"); !ok {
		t.Fatal("pinned download evicted")
	} else {
		r.Close()
	}
	if e := SailfishRemoveTracks(dir, []string{"12"}); e != nil {
		t.Fatal(e)
	}
	if r, _, ok := c.Get("12.FLAC.123"); ok {
		r.Close()
		t.Fatal("explicit removal did not remove pin's file")
	}
}

func TestSFDownloadKeyBindsBothTrackIDs(t *testing.T) {
	if got := SailfishDownloadKey("12", "12", "FLAC"); got != "12.FLAC" {
		t.Fatalf("existing key changed: %q", got)
	}
	if got := SailfishDownloadKey("12", "123", "FLAC"); got != "12.FLAC.123" {
		t.Fatalf("replacement key: %q", got)
	}
	if got := SailfishCachedMediaID("12", "12.FLAC.123", "FLAC"); got != "123" {
		t.Fatalf("replacement media ID: %q", got)
	}
	for _, key := range []string{"123.FLAC", "12.MP3_320.123", "12.FLAC.0", "12.FLAC.0123", "12.FLAC.12", "12.FLAC.123.456", "12.FLAC./123"} {
		if SailfishCachedMediaID("12", key, "FLAC") != "" {
			t.Errorf("unexpected key accepted: %q", key)
		}
	}
}

func TestSFReplacementDownloadCommitAndRetry(t *testing.T) {
	dir := t.TempDir()
	c, err := New(dir, 1<<20)
	if err != nil {
		t.Fatal(err)
	}
	key := SailfishDownloadKey("12", "123", "MP3_320")
	meta := StreamMeta{Format: "MP3_320", Encrypted: true, DurationMS: 17000}
	ctx := context.Background()
	const ciphertext = "complete ciphertext"
	if err := c.SailfishStoreDownload(ctx, key, meta, strings.NewReader(ciphertext), int64(len(ciphertext))); err != nil {
		t.Fatal(err)
	}
	if _, ok := c.GetMetaForTrack("12"); ok {
		t.Fatal("replacement metadata surfaced as the original media")
	}
	newMeta := meta
	newMeta.DurationMS++
	if err := c.SailfishStoreDownload(ctx, key, newMeta, strings.NewReader("short"), 100); !errors.Is(err, io.ErrUnexpectedEOF) {
		t.Fatalf("expected an incomplete download error, got %v", err)
	}
	cancelled, cancel := context.WithCancel(ctx)
	cancel()
	if err := c.SailfishStoreDownload(cancelled, key, newMeta, strings.NewReader("new"), 3); !errors.Is(err, context.Canceled) {
		t.Fatalf("expected a cancelled download error, got %v", err)
	}
	w, err := c.Put(key)
	if err != nil {
		t.Fatal(err)
	}
	if err := c.SailfishStoreDownload(ctx, key, newMeta, strings.NewReader("new"), 3); err == nil {
		t.Fatal("expected a busy writer error")
	}
	if err := w.Close(); err != nil {
		t.Fatal(err)
	}
	reopened, err := New(dir, 1<<20)
	if err != nil {
		t.Fatal(err)
	}
	r, _, ok := reopened.Get(key)
	if !ok {
		t.Fatal("original committed entry lost")
	}
	defer r.Close()
	raw, err := io.ReadAll(r)
	if err != nil || string(raw) != ciphertext {
		t.Fatalf("original ciphertext changed: %q, %v", raw, err)
	}
	if got, ok := reopened.GetMeta(key); !ok || got != meta {
		t.Fatalf("original metadata changed: %+v, %t", got, ok)
	}
}
