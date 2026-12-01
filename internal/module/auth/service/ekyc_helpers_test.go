package service

import (
	"strings"
	"testing"
)

// BUG-03: masking never panics and never echoes a short value back.
func TestMaskNIKValue(t *testing.T) {
	for _, in := range []string{"", "1", "1234567", "12345678", "3201234567890001"} {
		got := maskNIKValue(in)
		if len(in) < 8 && strings.ContainsAny(got, "0123456789") {
			t.Fatalf("NIK pendek %q tidak boleh tampil apa adanya: %q", in, got)
		}
	}
	if got := maskNIKValue("3201234567890001"); !strings.HasPrefix(got, "3201") || !strings.HasSuffix(got, "0001") || strings.Contains(got, "23456789") {
		t.Fatalf("NIK 16 digit salah dimasking: %q", got)
	}
}

func TestValidNIK(t *testing.T) {
	if !validNIK("3201234567890001") {
		t.Fatal("NIK 16 digit ditolak")
	}
	for _, bad := range []string{"", "1234567", "320123456789000A", "32012345678900011"} {
		if validNIK(bad) {
			t.Fatalf("NIK %q harus ditolak", bad)
		}
	}
}
