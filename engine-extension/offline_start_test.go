// SPDX-License-Identifier: AGPL-3.0-only
package main

import (
	"context"
	"strings"
	"testing"

	"github.com/Cycl0o0/OpenDeezer/v3/internal/mediacache"
)

func TestSFCachedPlanKeepsTheExactSource(t *testing.T) {
	cache, err := mediacache.New(t.TempDir(), 1<<20)
	if err != nil {
		t.Fatal(err)
	}
	for _, mediaID := range []string{"12", "123"} {
		key := mediacache.SailfishDownloadKey("12", mediaID, "FLAC")
		meta := mediacache.StreamMeta{Format: "FLAC", Encrypted: true, DurationMS: 12345}
		if err := cache.SailfishStoreDownload(context.Background(), key, meta, strings.NewReader("ciphertext"), 10); err != nil {
			t.Fatal(err)
		}
		plan, duration := sfCachedPlan(cache, "12", key)
		if plan == nil || plan.TrackID != mediaID || plan.CacheKey != key ||
			plan.CDNURL != "" || plan.Refresh != nil || plan.Preview || !plan.Encrypted || duration != meta.DurationMS {
			t.Fatalf("invalid offline plan for %s: %+v, duration %d", key, plan, duration)
		}
		if other, _ := sfCachedPlan(cache, "21", key); other != nil {
			t.Fatal("a different library track could use this download")
		}
	}
}
