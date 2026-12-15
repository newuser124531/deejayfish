package deezer

import "testing"

func TestSFValidateLibraryID(t *testing.T) {
	for _, id := range []string{"1", "1234567890"} {
		if !sfValidID(id) {
			t.Fatal("valid ID rejected")
		}
	}
	for _, id := range []string{"", "0", "01", "-1", "+1", "1/2", "1.0", "18446744073709551616"} {
		if sfValidID(id) {
			t.Fatal("invalid ID accepted")
		}
	}
}
