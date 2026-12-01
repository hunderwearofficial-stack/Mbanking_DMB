package integration

import (
	"net/http"
	"testing"

	"mbanking-bpr/internal/model"
)

// SEC-11: a chatbot FAQ written by one officer reaches customers only after a second
// officer approves it; the maker cannot approve their own change.
func TestIntegration_FAQChangeNeedsApproval(t *testing.T) {
	e := setupIT(t)
	e.seedAdmin("faq_maker", model.AdminRoleMarketing)
	e.seedAdmin("faq_checker", model.AdminRoleCompliance)
	maker := map[string]string{"Authorization": "Bearer " + e.adminLogin("faq_maker")}

	const topic = "Jam operasional uji integrasi"
	r := e.call("POST", "/api/v1/admin/helpdesk/faqs", map[string]interface{}{
		"topic": topic, "keywords": "jam buka", "answer": "Senin-Jumat 08.00-15.00", "is_active": true,
	}, maker)
	if r.Status != http.StatusOK {
		t.Fatalf("pengajuan FAQ: %d %v", r.Status, r.Body)
	}
	countFAQ := func() int64 {
		var n int64
		e.db.Model(&model.HelpdeskFAQ{}).Where("topic = ?", topic).Count(&n)
		return n
	}
	if countFAQ() != 0 {
		t.Fatal("FAQ tidak boleh tampil sebelum disetujui petugas lain")
	}

	appr, _ := r.data()["approval_request"].(map[string]interface{})
	if appr == nil {
		t.Fatalf("respons harus memuat approval_request: %v", r.Body)
	}
	target, _ := appr["target_id"].(string)

	// The maker (MARKETING) cannot reach the approval endpoint at all; a second SA/CO approves.
	if rr := e.call("POST", "/api/v1/admin/approvals/"+appr["id"].(string)+"/approve", map[string]string{"note": "x"}, maker); rr.Status == http.StatusOK {
		t.Fatal("pembuat perubahan tidak boleh menyetujui sendiri")
	}
	if rr := e.approvePending(model.ApprovalFAQChange, target, e.adminLogin("faq_checker")); rr.Status != http.StatusOK {
		t.Fatalf("persetujuan FAQ: %d %v", rr.Status, rr.Body)
	}
	if countFAQ() != 1 {
		t.Fatal("FAQ harus tampil setelah disetujui")
	}
}
