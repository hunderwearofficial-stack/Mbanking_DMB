package tilaka

import (
	"context"
	"testing"
)

// SEC-06: without configuration nothing is reported as verified.
func TestNotConfiguredNeverClaimsVerification(t *testing.T) {
	c := NewClient(Config{})
	if c.IsLive() {
		t.Fatal("klien tanpa kredensial tidak boleh live")
	}
	res, err := c.VerifyKTPAndSelfie(context.Background(), VerifyRequest{NIK: "3201234567890001"})
	if err != nil || res == nil {
		t.Fatalf("unexpected: %v", err)
	}
	if res.DukcapilMatched || res.LivenessScore != 0 || res.FaceMatchScore != 0 || res.Provider != "TILAKA_NOT_CONFIGURED" {
		t.Fatalf("hasil tanpa verifikasi tidak boleh mengklaim cocok/skor: %+v", res)
	}
}
