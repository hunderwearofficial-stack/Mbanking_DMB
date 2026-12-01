package analytics

import (
	"net/http"
	"strconv"
	"strings"
	"time"

	"mbanking-bpr/pkg/middleware"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"gorm.io/gorm"
)

type MenuVisitLog struct {
	ID        string    `gorm:"primaryKey;type:varchar(64)" json:"id"`
	UserID    string    `gorm:"index;type:varchar(64)" json:"user_id"`
	MenuKey   string    `gorm:"index;type:varchar(64)" json:"menu_key"`
	MenuLabel string    `gorm:"type:varchar(120)" json:"menu_label"`
	CreatedAt time.Time `gorm:"index" json:"created_at"`
}

func (MenuVisitLog) TableName() string { return "menu_visit_logs" }

type MenuVisitStat struct {
	MenuKey     string `json:"menu_key"`
	MenuLabel   string `json:"menu_label"`
	TotalVisits int64  `json:"total_visits"`
	UniqueUsers int64  `json:"unique_users"`
}

type Tracker struct {
	db *gorm.DB
}

func NewTracker(db *gorm.DB) *Tracker {
	// Table created by migration 0031 (BUG-07: no runtime DDL).
	return &Tracker{db: db}
}

// RecordVisit: POST /api/v1/analytics/menu-visit
func (t *Tracker) RecordVisit(c *gin.Context) {
	var req struct {
		MenuKey   string `json:"menu_key" binding:"required"`
		MenuLabel string `json:"menu_label"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "menu_key wajib diisi"})
		return
	}
	key := strings.TrimSpace(req.MenuKey)
	if len(key) > 64 {
		key = key[:64]
	}
	label := strings.TrimSpace(req.MenuLabel)
	if label == "" {
		label = key
	}
	if len(label) > 120 {
		label = label[:120]
	}
	uid := c.GetString(middleware.CtxUserID) // BUG-02: the key set by AuthMiddleware
	if t.db != nil && key != "" {
		_ = t.db.Create(&MenuVisitLog{
			ID:        uuid.NewString(),
			UserID:    uid,
			MenuKey:   key,
			MenuLabel: label,
			CreatedAt: time.Now(),
		}).Error
	}
	c.JSON(http.StatusOK, gin.H{"success": true, "data": gin.H{"ok": true}})
}

// AdminTopMenus: GET /api/v1/admin/analytics/menu-visits?days=7
func (t *Tracker) AdminTopMenus(c *gin.Context) {
	days, _ := strconv.Atoi(c.DefaultQuery("days", "7"))
	if days < 1 {
		days = 1
	}
	if days > 90 {
		days = 90
	}

	if t.db == nil {
		c.JSON(http.StatusOK, gin.H{"days": days, "total_visits": 0, "menus": []MenuVisitStat{}})
		return
	}

	wib := time.FixedZone("WIB", 7*3600)
	now := time.Now().In(wib)
	var since time.Time
	if days == 1 {
		since = time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, wib)
	} else {
		since = now.AddDate(0, 0, -days)
	}

	var stats []MenuVisitStat
	if err := t.db.Model(&MenuVisitLog{}).
		Select("menu_key, MAX(menu_label) AS menu_label, COUNT(*) AS total_visits, COUNT(DISTINCT user_id) AS unique_users").
		Where("created_at >= ?", since).
		Group("menu_key").
		Order("total_visits DESC").
		Limit(15).
		Scan(&stats).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "gagal memuat analitik menu"})
		return
	}

	var totalAll int64
	for _, s := range stats {
		totalAll += s.TotalVisits
	}

	c.JSON(http.StatusOK, gin.H{
		"days":         days,
		"total_visits": totalAll,
		"menus":        stats,
	})
}
