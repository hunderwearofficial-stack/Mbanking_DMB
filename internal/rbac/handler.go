package rbac

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"regexp"
	"strings"
	"time"

	"mbanking-bpr/internal/model"
	"mbanking-bpr/pkg/middleware"
	"mbanking-bpr/pkg/response"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

type AdminRole struct {
	Code         string    `json:"code" gorm:"primaryKey;type:varchar(40)"`
	Name         string    `json:"name" gorm:"type:varchar(80);not null"`
	Description  string    `json:"description" gorm:"type:text;not null;default:''"`
	AllowedMenus string    `json:"-" gorm:"type:text;not null;default:'[\"dashboard\"]'"`
	IsSystem     bool      `json:"is_system" gorm:"type:boolean;default:false"`
	CreatedAt    time.Time `json:"created_at" gorm:"autoCreateTime"`
	UpdatedAt    time.Time `json:"updated_at" gorm:"autoUpdateTime"`
}

func (AdminRole) TableName() string { return "admin_roles" }

type RoleView struct {
	Code         string    `json:"code"`
	Name         string    `json:"name"`
	Description  string    `json:"description"`
	AllowedMenus []string  `json:"allowed_menus"`
	IsSystem     bool      `json:"is_system"`
	UpdatedAt    time.Time `json:"updated_at"`
}

type MenuItem struct {
	Key   string `json:"key"`
	Label string `json:"label"`
	Group string `json:"group"`
}

var MenuCatalog = []MenuItem{
	{Key: "dashboard", Label: "Dashboard", Group: "Utama"},
	{Key: "customers", Label: "Nasabah & Perangkat", Group: "Layanan & Operasional"},
	{Key: "ekyc", Label: "Verifikasi e-KYC", Group: "Layanan & Operasional"},
	{Key: "product-applications", Label: "Pengajuan Produk", Group: "Layanan & Operasional"},
	{Key: "deposit-disbursements", Label: "Pencairan Deposito", Group: "Layanan & Operasional"},
	{Key: "withdrawals", Label: "Penarikan Tabungan", Group: "Layanan & Operasional"},
	{Key: "master-banks", Label: "Master Bank & Biaya", Group: "Layanan & Operasional"},
	{Key: "helpdesk", Label: "Chatbot & FAQ", Group: "Layanan & Operasional"},
	{Key: "cs-calls", Label: "Telepon Contact Center", Group: "Layanan & Operasional"},
	{Key: "content", Label: "Konten Aplikasi", Group: "Konten & Komunikasi"},
	{Key: "terms", Label: "Syarat & Ketentuan", Group: "Konten & Komunikasi"},
	{Key: "push", Label: "Notifikasi Push", Group: "Konten & Komunikasi"},
	{Key: "approvals", Label: "Persetujuan (Maker-Checker)", Group: "Tata Kelola"},
	{Key: "audit", Label: "Audit Trail", Group: "Tata Kelola"},
	{Key: "admin-users", Label: "Manajemen Petugas & Peran", Group: "Tata Kelola"},
	{Key: "settings", Label: "Pengaturan Sistem", Group: "Tata Kelola"},
}

var defaultRoles = []struct {
	Code  string
	Name  string
	Desc  string
	Menus []string
	Sys   bool
}{
	{
		Code: "SUPER_ADMIN",
		Name: "Super Admin",
		Desc: "Akses penuh seluruh modul operasional, RBAC, audit trail, dan pengaturan sistem.",
		Menus: []string{
			"dashboard", "customers", "ekyc", "product-applications", "deposit-disbursements",
			"withdrawals", "master-banks", "helpdesk", "cs-calls", "content", "terms", "push",
			"approvals", "audit", "admin-users", "settings",
		},
		Sys: true,
	},
	{
		Code:  "CS",
		Name:  "Customer Service",
		Desc:  "Layanan nasabah: reset perangkat, verifikasi e-KYC, pengajuan, helpdesk, dan telepon CS.",
		Menus: []string{"dashboard", "customers", "ekyc", "product-applications", "deposit-disbursements", "helpdesk", "cs-calls", "terms"},
	},
	{
		Code:  "MARKETING",
		Name:  "Marketing",
		Desc:  "Konten aplikasi mobile, kampanye notifikasi push, pengajuan produk, dan FAQ.",
		Menus: []string{"dashboard", "content", "push", "customers", "product-applications", "deposit-disbursements", "helpdesk"},
	},
	{
		Code:  "COMPLIANCE",
		Name:  "Compliance / Auditor",
		Desc:  "Pengawasan OJK, audit trail, persetujuan maker-checker, dan syarat & ketentuan.",
		Menus: []string{"dashboard", "customers", "ekyc", "product-applications", "deposit-disbursements", "helpdesk", "cs-calls", "content", "terms", "push", "approvals", "audit"},
	},
	{
		Code:  "AKUNTING",
		Name:  "Akunting",
		Desc:  "Memproses penarikan tabungan nasabah serta mengelola master bank dan tarif biaya transfer.",
		Menus: []string{"dashboard", "withdrawals", "master-banks"},
	},
}

type Handler struct {
	db *gorm.DB
}

func NewHandler(db *gorm.DB) *Handler {
	if db != nil {
		_ = db.AutoMigrate(&AdminRole{})
		ensureDefaultRoles(db)
	}
	return &Handler{db: db}
}

func ensureDefaultRoles(db *gorm.DB) {
	if db == nil {
		return
	}
	var count int64
	if err := db.Model(&AdminRole{}).Count(&count).Error; err == nil && count > 0 {
		return
	}
	for _, r := range defaultRoles {
		b, _ := json.Marshal(r.Menus)
		_ = db.Clauses(clause.OnConflict{DoNothing: true}).Create(&AdminRole{
			Code:         r.Code,
			Name:         r.Name,
			Description:  r.Desc,
			AllowedMenus: string(b),
			IsSystem:     r.Sys,
		}).Error
	}
}

func decodeMenus(raw string) []string {
	var out []string
	_ = json.Unmarshal([]byte(raw), &out)
	if len(out) == 0 {
		return []string{"dashboard"}
	}
	return out
}

func (h *Handler) allowedMenusForRole(ctx context.Context, roleCode string) ([]string, bool) {
	roleCode = strings.ToUpper(strings.TrimSpace(roleCode))
	if roleCode == model.AdminRoleSuperAdmin {
		all := make([]string, 0, len(MenuCatalog))
		for _, m := range MenuCatalog {
			all = append(all, m.Key)
		}
		return all, true
	}
	if h.db != nil {
		var r AdminRole
		if err := h.db.WithContext(ctx).Where("code = ?", roleCode).First(&r).Error; err == nil {
			return decodeMenus(r.AllowedMenus), true
		}
	}
	for _, d := range defaultRoles {
		if d.Code == roleCode {
			return d.Menus, true
		}
	}
	return nil, false
}

func (h *Handler) RequireMenu(menuKey string, fallbackRoles ...string) gin.HandlerFunc {
	return h.RequireAnyMenu([]string{menuKey}, fallbackRoles...)
}

func (h *Handler) RequireAnyMenu(menuKeys []string, fallbackRoles ...string) gin.HandlerFunc {
	return func(c *gin.Context) {
		role := strings.ToUpper(strings.TrimSpace(c.GetString(middleware.CtxAdminRole)))
		if role == model.AdminRoleSuperAdmin {
			c.Next()
			return
		}
		if menus, ok := h.allowedMenusForRole(c.Request.Context(), role); ok {
			for _, m := range menus {
				for _, target := range menuKeys {
					if m == target {
						c.Next()
						return
					}
				}
			}
		} else {
			for _, fb := range fallbackRoles {
				if role == fb {
					c.Next()
					return
				}
			}
		}
		response.Error(c, http.StatusForbidden, "Peran Anda tidak memiliki akses ke menu ini", "FORBIDDEN", nil)
		c.Abort()
	}
}

func (h *Handler) MyPermissions(c *gin.Context) {
	role := strings.ToUpper(strings.TrimSpace(c.GetString(middleware.CtxAdminRole)))
	menus, ok := h.allowedMenusForRole(c.Request.Context(), role)
	if !ok {
		menus = []string{"dashboard"}
	}
	response.Success(c, "Hak akses peran aktif", gin.H{
		"role":          role,
		"allowed_menus": menus,
		"menus":         MenuCatalog,
	})
}

func (h *Handler) listAllRoleViews(ctx context.Context) []RoleView {
	var rows []AdminRole
	if h.db != nil {
		_ = h.db.WithContext(ctx).Order("is_system DESC, name ASC").Find(&rows).Error
	}
	if len(rows) == 0 {
		out := make([]RoleView, 0, len(defaultRoles))
		for _, d := range defaultRoles {
			out = append(out, RoleView{
				Code:         d.Code,
				Name:         d.Name,
				Description:  d.Desc,
				AllowedMenus: d.Menus,
				IsSystem:     d.Sys,
			})
		}
		return out
	}
	out := make([]RoleView, 0, len(rows))
	for _, r := range rows {
		out = append(out, RoleView{
			Code:         r.Code,
			Name:         r.Name,
			Description:  r.Description,
			AllowedMenus: decodeMenus(r.AllowedMenus),
			IsSystem:     r.IsSystem,
			UpdatedAt:    r.UpdatedAt,
		})
	}
	return out
}

func (h *Handler) ListRoles(c *gin.Context) {
	response.Success(c, "Daftar master peran", gin.H{
		"roles": h.listAllRoleViews(c.Request.Context()),
		"menus": MenuCatalog,
	})
}

var roleCodePattern = regexp.MustCompile(`^[A-Z][A-Z0-9_]{1,39}$`)

func (h *Handler) UpsertRole(c *gin.Context) {
	var in struct {
		Code         string   `json:"code" binding:"required"`
		Name         string   `json:"name" binding:"required"`
		Description  string   `json:"description"`
		AllowedMenus []string `json:"allowed_menus" binding:"required"`
	}
	if err := c.ShouldBindJSON(&in); err != nil {
		response.Error(c, http.StatusBadRequest, "Data master peran tidak lengkap", "01", nil)
		return
	}

	code := strings.ToUpper(strings.TrimSpace(in.Code))
	code = strings.ReplaceAll(code, " ", "_")
	if !roleCodePattern.MatchString(code) {
		response.Error(c, http.StatusBadRequest, "Kode peran harus huruf kapital/angka/underscore (2-40 karakter)", "01", nil)
		return
	}
	name := strings.TrimSpace(in.Name)
	if name == "" {
		response.Error(c, http.StatusBadRequest, "Nama peran wajib diisi", "01", nil)
		return
	}

	validMenuSet := make(map[string]bool, len(MenuCatalog))
	for _, m := range MenuCatalog {
		validMenuSet[m.Key] = true
	}

	cleanMenus := []string{"dashboard"}
	seen := map[string]bool{"dashboard": true}
	for _, m := range in.AllowedMenus {
		k := strings.TrimSpace(m)
		if validMenuSet[k] && !seen[k] {
			seen[k] = true
			cleanMenus = append(cleanMenus, k)
		}
	}
	if code == model.AdminRoleSuperAdmin {
		cleanMenus = make([]string, 0, len(MenuCatalog))
		for _, m := range MenuCatalog {
			cleanMenus = append(cleanMenus, m.Key)
		}
	}

	rawMenus, _ := json.Marshal(cleanMenus)
	var existing AdminRole
	isSystem := code == model.AdminRoleSuperAdmin
	if err := h.db.WithContext(c.Request.Context()).Where("code = ?", code).First(&existing).Error; err == nil {
		isSystem = existing.IsSystem || isSystem
	}

	item := AdminRole{
		Code:         code,
		Name:         name,
		Description:  strings.TrimSpace(in.Description),
		AllowedMenus: string(rawMenus),
		IsSystem:     isSystem,
		UpdatedAt:    time.Now(),
	}
	if err := h.db.WithContext(c.Request.Context()).Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "code"}},
		DoUpdates: clause.AssignmentColumns([]string{"name", "description", "allowed_menus", "updated_at"}),
	}).Create(&item).Error; err != nil {
		response.Error(c, http.StatusInternalServerError, "Gagal menyimpan master peran", "99", nil)
		return
	}

	_ = h.db.WithContext(c.Request.Context()).Create(&model.AuditLog{
		ActorType: "ADMIN",
		ActorID:   c.GetString(middleware.CtxAdminID),
		ActorName: c.GetString(middleware.CtxAdminUsername),
		Action:    "ADMIN_ROLE_UPSERT",
		Target:    code,
		Status:    "SUCCESS",
		IPAddress: c.ClientIP(),
		Details:   fmt.Sprintf("name=%s menus=%s", name, string(rawMenus)),
	}).Error

	response.Success(c, "Master peran berhasil disimpan", gin.H{
		"roles": h.listAllRoleViews(c.Request.Context()),
		"menus": MenuCatalog,
	})
}

func (h *Handler) DeleteRole(c *gin.Context) {
	code := strings.ToUpper(strings.TrimSpace(c.Param("code")))
	if code == "" || code == model.AdminRoleSuperAdmin {
		response.Error(c, http.StatusBadRequest, "Peran sistem tidak dapat dihapus", "01", nil)
		return
	}

	var r AdminRole
	if err := h.db.WithContext(c.Request.Context()).Where("code = ?", code).First(&r).Error; err != nil {
		response.Error(c, http.StatusNotFound, "Peran tidak ditemukan", "01", nil)
		return
	}
	if r.IsSystem {
		response.Error(c, http.StatusBadRequest, "Peran sistem tidak dapat dihapus", "01", nil)
		return
	}

	var userCount int64
	_ = h.db.WithContext(c.Request.Context()).Model(&model.AdminUser{}).Where("role = ?", code).Count(&userCount).Error
	if userCount > 0 {
		response.Error(c, http.StatusBadRequest, fmt.Sprintf("Peran %s masih dipakai oleh %d petugas. Ubah peran petugas tersebut terlebih dahulu.", code, userCount), "01", nil)
		return
	}

	if err := h.db.WithContext(c.Request.Context()).Where("code = ?", code).Delete(&AdminRole{}).Error; err != nil {
		response.Error(c, http.StatusInternalServerError, "Gagal menghapus peran", "99", nil)
		return
	}

	response.Success(c, "Peran berhasil dihapus", gin.H{
		"roles": h.listAllRoleViews(c.Request.Context()),
		"menus": MenuCatalog,
	})
}
