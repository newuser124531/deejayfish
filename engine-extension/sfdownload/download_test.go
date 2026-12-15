package sfdownload

import (
	"bytes"
	"context"
	"io"
	"testing"
)

func TestSFExact(t *testing.T) {
	for _, x := range []struct {
		data string
		size int64
		ok   bool
	}{{"abc", 3, true}, {"ab", 3, false}, {"abcd", 3, false}, {"", 3, false}} {
		r := &ExactReader{Ctx: context.Background(), Src: bytes.NewBufferString(x.data), Remaining: x.size}
		_, e := io.Copy(io.Discard, r)
		if (e == nil) != x.ok {
			t.Fatal(x, e)
		}
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	_, e := io.Copy(io.Discard, &ExactReader{Ctx: ctx, Src: bytes.NewBufferString("abc"), Remaining: 3})
	if e == nil {
		t.Fatal("cancelled reader succeeded")
	}
}
func TestSFHosts(t *testing.T) {
	for _, s := range []string{"http://dzcdn.net/a", "https://dzcdn.net.evil.example/a", "https://foo@dzcdn.net/a", "https://127.0.0.1/a", "https://dzcdn.net:444/a", "https://dzcdn.net/a#fragment"} {
		if SafeURL(s) {
			t.Fatal(s)
		}
	}
	if !SafeURL("https://e-cdns-proxy-a.dzcdn.net/mobile/1/token") {
		t.Fatal("valid host rejected")
	}
}
