package adminnotif

import (
	"context"
	"fmt"
	"net/http"
	"sort"
	"strings"
	"time"

	"mbanking-bpr/internal/model"
	"mbanking-bpr/internal/push"
	"mbanking-bpr/pkg/crypto"
	"mbanking-bpr/pkg/middleware"
	"mbanking-bpr/pkg/response"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"gorm.io/gorm"
)

type AdminPushToken struct {
	ID        string    `gorm:"primaryKey;type:varchar(64)" json:"id"`
	AdminID   string    `gorm:"index;type:varchar(64)" json:"admin_id"`
	Token     string    `gorm:"uniqueIndex;type:text" json:"token"`
	UserAgent string    `gorm:"type:varchar(200)" json:"user_agent"`
	IsActive  bool      `gorm:"default:true" json:"is_active"`
	CreatedAt time.Time `json:"created_at"`
	UpdatedAt time.Time `json:"updated_at"`
}

func (AdminPushToken) TableName() string { return "admin_push_tokens" }

type NotificationItem struct {
	ID        string    `json:"id"`
	Kind      string    `json:"kind"`
	Tab       string    `json:"tab"`
	Title     string    `json:"title"`
	Subtitle  string    `json:"subtitle"`
	Badge     string    `json:"badge"`
	CreatedAt time.Time `json:"created_at"`
}

type Handler struct {
	db *gorm.DB
}

func NewHandler(db *gorm.DB) *Handler {
	if db != nil {
		_ = db.AutoMigrate(&AdminPushToken{})
	}
	return &Handler{db: db}
}

func (h *Handler) Feed(c *gin.Context) {
	if h.db == nil {
		response.Success(c, "Notifikasi admin", gin.H{
			"total_pending": 0,
			"counts":        gin.H{},
			"items":         []NotificationItem{},
		})
		return
	}

	ctx := c.Request.Context()
	var items []NotificationItem

	var apps []model.ProductApplication
	_ = h.db.WithContext(ctx).
		Where("status = ?", "PENDING").
		Order("created_at DESC").
		Limit(20).
		Find(&apps).Error

	var appCount, disbCount int64
	_ = h.db.WithContext(ctx).Model(&model.ProductApplication{}).
		Where("status = ? AND product_type <> ?", "PENDING", "PENCAIRAN_DEPOSITO").
		Count(&appCount).Error
	_ = h.db.WithContext(ctx).Model(&model.ProductApplication{}).
		Where("status = ? AND product_type = ?", "PENDING", "PENCAIRAN_DEPOSITO").
		Count(&disbCount).Error

	for _, a := range apps {
		tab := "product-applications"
		kind := "application"
		badge := "Pengajuan"
		title := fmt.Sprintf("Pengajuan %s", a.ProductName)
		if a.ProductType == "PENCAIRAN_DEPOSITO" {
			tab = "deposit-disbursements"
			kind = "disbursement"
			badge = "Pencairan"
			title = fmt.Sprintf("Pencairan %s", a.ProductName)
		}
		items = append(items, NotificationItem{
			ID:        "app:" + a.ID,
			Kind:      kind,
			Tab:       tab,
			Title:     title,
			Subtitle:  fmt.Sprintf("%s • %s", a.FullName, a.ProductType),
			Badge:     badge,
			CreatedAt: a.CreatedAt,
		})
	}

	var ekycs []model.EkycSubmission
	var ekycCount int64
	_ = h.db.WithContext(ctx).Model(&model.EkycSubmission{}).Where("status = ?", "PENDING").Count(&ekycCount).Error
	_ = h.db.WithContext(ctx).Where("status = ?", "PENDING").Order("created_at DESC").Limit(10).Find(&ekycs).Error
	for _, e := range ekycs {
		label := "Aktivasi e-KYC"
		if strings.EqualFold(e.SubmissionType, "NEW_ACCOUNT") {
			label = "Pembukaan Rekening Baru"
		}
		name := strings.TrimSpace(e.FullName)
		if name == "" {
			name = "Nasabah"
		}
		items = append(items, NotificationItem{
			ID:        "ekyc:" + e.ID,
			Kind:      "ekyc",
			Tab:       "ekyc",
			Title:     label,
			Subtitle:  fmt.Sprintf("%s • %s", name, e.PhoneNumber),
			Badge:     "e-KYC",
			CreatedAt: e.CreatedAt,
		})
	}

	var inquiries []model.HelpdeskInquiry
	var helpdeskCount int64
	_ = h.db.WithContext(ctx).Model(&model.HelpdeskInquiry{}).Where("status = ?", "OPEN").Count(&helpdeskCount).Error
	_ = h.db.WithContext(ctx).Where("status = ?", "OPEN").Order("created_at DESC").Limit(10).Find(&inquiries).Error
	for _, q := range inquiries {
		items = append(items, NotificationItem{
			ID:        "helpdesk:" + q.ID,
			Kind:      "helpdesk",
			Tab:       "helpdesk",
			Title:     "Pertanyaan Helpdesk Baru",
			Subtitle:  fmt.Sprintf("%s: %s", q.FullName, q.Question),
			Badge:     "Helpdesk",
			CreatedAt: q.CreatedAt,
		})
	}

	var approvals []model.ApprovalRequest
	var approvalCount int64
	_ = h.db.WithContext(ctx).Model(&model.ApprovalRequest{}).Where("status = ?", "PENDING").Count(&approvalCount).Error
	_ = h.db.WithContext(ctx).Where("status = ?", "PENDING").Order("requested_at DESC").Limit(10).Find(&approvals).Error
	for _, ap := range approvals {
		items = append(items, NotificationItem{
			ID:        "approval:" + ap.ID,
			Kind:      "approval",
			Tab:       "approvals",
			Title:     "Menunggu Persetujuan",
			Subtitle:  ap.Summary,
			Badge:     "Approval",
			CreatedAt: ap.RequestedAt,
		})
	}

	type pendingWithdrawalRow struct {
		ID            string
		CustomerName  string
		DestBankName  string
		DestAccountNo string
		CreatedAt     time.Time
	}
	var withdrawalCount int64
	var withdrawals []pendingWithdrawalRow
	_ = h.db.WithContext(ctx).Table("savings_withdrawals").Where("status = ?", "PENDING").Count(&withdrawalCount).Error
	_ = h.db.WithContext(ctx).Table("savings_withdrawals").
		Select("id, customer_name, dest_bank_name, dest_account_no, created_at").
		Where("status = ?", "PENDING").
		Order("created_at DESC").
		Limit(10).
		Scan(&withdrawals).Error
	for _, w := range withdrawals {
		items = append(items, NotificationItem{
			ID:        "withdrawal:" + w.ID,
			Kind:      "withdrawal",
			Tab:       "withdrawals",
			Title:     "Penarikan Tabungan",
			Subtitle:  fmt.Sprintf("%s • %s (%s)", w.CustomerName, w.DestBankName, w.DestAccountNo),
			Badge:     "Akunting",
			CreatedAt: w.CreatedAt,
		})
	}

	sort.Slice(items, func(i, j int) bool {
		return items[i].CreatedAt.After(items[j].CreatedAt)
	})
	if len(items) > 25 {
		items = items[:25]
	}

	totalPending := appCount + disbCount + ekycCount + helpdeskCount + approvalCount + withdrawalCount
	response.Success(c, "Notifikasi admin", gin.H{
		"total_pending": totalPending,
		"counts": gin.H{
			"product_applications":  appCount,
			"deposit_disbursements": disbCount,
			"ekyc":                  ekycCount,
			"helpdesk":              helpdeskCount,
			"approvals":             approvalCount,
			"withdrawals":           withdrawalCount,
		},
		"items": items,
	})
}

func (h *Handler) RegisterFCMToken(c *gin.Context) {
	if h.db == nil {
		response.Error(c, http.StatusServiceUnavailable, "Database tidak tersedia", "", nil)
		return
	}
	var req struct {
		Token string `json:"token" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.Token) == "" {
		response.BadRequest(c, "Token FCM wajib diisi", nil)
		return
	}
	tok := strings.TrimSpace(req.Token)
	adminID := c.GetString(middleware.CtxAdminID)
	ua := strings.TrimSpace(c.Request.UserAgent())
	if len(ua) > 200 {
		ua = ua[:200]
	}

	var existing AdminPushToken
	if err := h.db.WithContext(c.Request.Context()).Where("token = ?", tok).First(&existing).Error; err == nil {
		_ = h.db.WithContext(c.Request.Context()).Model(&existing).Updates(map[string]interface{}{
			"admin_id":   adminID,
			"user_agent": ua,
			"is_active":  true,
			"updated_at": time.Now(),
		}).Error
	} else {
		_ = h.db.WithContext(c.Request.Context()).Create(&AdminPushToken{
			ID:        uuid.NewString(),
			AdminID:   adminID,
			Token:     tok,
			UserAgent: ua,
			IsActive:  true,
			CreatedAt: time.Now(),
			UpdatedAt: time.Now(),
		}).Error
	}
	response.Success(c, "Token notifikasi web Backoffice terdaftar", gin.H{"registered": true})
}

func NotifyAdminsAsync(db *gorm.DB, title, body, tab string) {
	if db == nil {
		return
	}
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 12*time.Second)
		defer cancel()

		var cfg push.Settings
		if err := db.WithContext(ctx).First(&cfg).Error; err != nil || !cfg.Enabled || cfg.CredentialEnc == nil {
			return
		}
		rawCred, err := crypto.DecryptString(strings.TrimSpace(*cfg.CredentialEnc))
		if err != nil {
			return
		}
		cred, err := push.ParseCredential([]byte(rawCred))
		if err != nil {
			return
		}

		var tokens []AdminPushToken
		if err := db.WithContext(ctx).Where("is_active = ?", true).Find(&tokens).Error; err != nil || len(tokens) == 0 {
			return
		}

		client := push.NewClient(cred, "", "")
		for _, t := range tokens {
			_, sendErr := client.Send(ctx, push.Message{
				Token:    t.Token,
				Title:    title,
				Body:     body,
				Category: "ADMIN_ALERT",
				Ref:      tab,
			}, false)
			if sendErr != nil && strings.Contains(strings.ToUpper(sendErr.Error()), "UNREGISTERED") {
				_ = db.WithContext(ctx).Model(&AdminPushToken{}).Where("id = ?", t.ID).Update("is_active", false).Error
			}
		}
	}()
}

func NotifyOnSuccess(db *gorm.DB, title, body, tab string) gin.HandlerFunc {
	return func(c *gin.Context) {
		c.Next()
		status := c.Writer.Status()
		if status >= 200 && status < 300 && !c.IsAborted() {
			NotifyAdminsAsync(db, title, body, tab)
		}
	}
}
