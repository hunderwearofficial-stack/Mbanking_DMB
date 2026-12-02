package database

import (
	"context"
	"errors"
	"time"

	"mbanking-bpr/internal/audit"
	"mbanking-bpr/internal/model"
	"mbanking-bpr/pkg/logger"
	"mbanking-bpr/pkg/security"

	"gorm.io/gorm"
)

func BootstrapAdmin(db *gorm.DB, username, password string) error {
	return BootstrapAdminWithEmail(db, username, password, "", false)
}

func BootstrapAdminWithEmail(db *gorm.DB, username, password, email string, forceReset bool) error {
	if db == nil || username == "" || password == "" {
		return nil
	}
	if security.IsCompromisedCredential(password) || len(password) < 12 {
		return errors.New("ADMIN_BOOTSTRAP_PASSWORD terlalu lemah atau termasuk kredensial yang terpublikasi")
	}
	hash, err := security.HashPassword(password)
	if err != nil {
		return err
	}
	var admin model.AdminUser
	err = db.Where("username = ?", username).First(&admin).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {

		admin = model.AdminUser{
			Username: username, FullName: "Super Administrator (bootstrap)", Email: email, PasswordHash: hash,
			Role: model.AdminRoleSuperAdmin, IsActive: true, MustChangePassword: true,
			CreatedAt: time.Now(), UpdatedAt: time.Now(),
		}
		if err := db.Create(&admin).Error; err != nil {
			return err
		}
		logger.GetLogger().Warn("Akun SUPER_ADMIN bootstrap dibuat. Hapus ADMIN_BOOTSTRAP_* dari environment setelah login pertama.", map[string]interface{}{"username": username})
		return nil
	}
	if err != nil {
		return err
	}
	if !forceReset {
		logger.GetLogger().Info("Akun SUPER_ADMIN bootstrap sudah ada; tidak diubah. Hapus ADMIN_BOOTSTRAP_* dari environment.", map[string]interface{}{"username": username})
		return nil
	}
	now := time.Now()
	updates := map[string]interface{}{
		"password_hash": hash, "role": model.AdminRoleSuperAdmin, "is_active": true,
		"must_change_password": true, "password_changed_at": now,
		"failed_login_attempts": 0, "locked_until": nil, "updated_at": now,
	}
	if email != "" {
		updates["email"] = email
	}
	if err := db.Model(&model.AdminUser{}).Where("id = ?", admin.ID).Updates(updates).Error; err != nil {
		return err
	}
	audit.Record(context.Background(), db, "SYSTEM", "bootstrap", "ADMIN_BOOTSTRAP_FORCE_RESET", "ADMIN_BOOTSTRAP_RESET", username, "DANGER", "SERVER",
		"Password SUPER_ADMIN di-reset dari environment (ADMIN_BOOTSTRAP_FORCE_RESET); wajib diganti saat login berikutnya")
	logger.GetLogger().Warn("Password akun SUPER_ADMIN bootstrap di-reset (ADMIN_BOOTSTRAP_FORCE_RESET). Matikan flag dan hapus ADMIN_BOOTSTRAP_* setelah digunakan.", map[string]interface{}{"username": username})
	return nil
}
