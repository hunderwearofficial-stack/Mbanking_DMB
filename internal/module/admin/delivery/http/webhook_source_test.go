package http

import "testing"

// SEC-09: CBS_WEBHOOK_ALLOWED_IPS accepts single IPs and CIDRs.
func TestWebhookSourceAllowlist(t *testing.T) {
	allow := parseAllowedSources([]string{"10.20.30.40", "192.168.10.0/24", "bukan-ip"})
	cases := map[string]bool{"10.20.30.40": true, "10.20.30.41": false, "192.168.10.77": true, "192.168.11.1": false, "": false}
	for ip, want := range cases {
		if got := sourceAllowed(allow, ip); got != want {
			t.Errorf("sourceAllowed(%q) = %v, want %v", ip, got, want)
		}
	}
}
