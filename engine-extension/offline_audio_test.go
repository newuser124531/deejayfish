// SPDX-License-Identifier: AGPL-3.0-only
package audio

import (
	"bytes"
	"context"
	"testing"

	"github.com/Cycl0o0/OpenDeezer/v3/internal/deezer"
	"github.com/Cycl0o0/OpenDeezer/v3/internal/mediacache"
)

func TestSFReplacementOfflineDecryptsTheSavedMedia(t *testing.T) {
	const original, media, format = "1836232067", "2629694222", "MP3_320"
	ciphertext := makeCipher(100000)
	want, err := deezer.DecryptTrack(media, ciphertext)
	if err != nil {
		t.Fatal(err)
	}
	if originalBytes, _ := deezer.DecryptTrack(original, ciphertext); bytes.Equal(originalBytes, want) {
		t.Fatal("fixture does not distinguish the original and replacement decryption keys")
	}
	mc := newTestCache(t)
	key := mediacache.SailfishDownloadKey(original, media, format)
	meta := mediacache.StreamMeta{Format: format, Encrypted: true}
	if err := mc.SailfishStoreDownload(context.Background(), key, meta, bytes.NewReader(ciphertext), int64(len(ciphertext))); err != nil {
		t.Fatal(err)
	}
	plan, err := deezer.New("").PrepareStreamCached(original, mc)
	if err != nil || plan == nil || plan.TrackID != media || plan.CacheKey != key || plan.CDNURL != "" {
		t.Fatalf("cache-only replacement lookup: plan=%+v, err=%v", plan, err)
	}
	s := newSource(plan, 10000)
	s.cache = mc
	s.download()
	if e := s.lastErr(); e != "" {
		t.Fatalf("offline playback: %v", e)
	}
	if got := drainStreamBuffer(s.sb); !bytes.Equal(got, want) {
		t.Fatalf("replacement playback produced %d bytes, want %d matching bytes", len(got), len(want))
	}
}
