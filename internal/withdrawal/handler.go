package withdrawal

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"regexp"
	"strings"
	"time"

	"mbanking-bpr/internal/adminnotif"
	"mbanking-bpr/internal/cbsprovider"
	"mbanking-bpr/internal/domain"
	"mbanking-bpr/internal/model"
	"mbanking-bpr/pkg/middleware"
	"mbanking-bpr/pkg/money"
	"mbanking-bpr/pkg/response"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

type SavedBankAccount struct {
	ID                string    `json:"id" gorm:"primaryKey;type:varchar(64)"`
	UserID            string    `json:"user_id" gorm:"type:varchar(64);index;not null"`
	BankCode          string    `json:"bank_code" gorm:"type:varchar(32);not null"`
	BankName          string    `json:"bank_name" gorm:"type:varchar(100);not null"`
	AccountNumber     string    `json:"account_number" gorm:"type:varchar(40);not null"`
	AccountHolderName string    `json:"account_holder_name" gorm:"type:varchar(120);not null"`
	NameMatched       bool      `json:"name_matched" gorm:"type:boolean;default:false"`
	CreatedAt         time.Time `json:"created_at" gorm:"autoCreateTime"`
	UpdatedAt         time.Time `json:"updated_at" gorm:"autoUpdateTime"`
}

func (SavedBankAccount) TableName() string { return "saved_bank_accounts" }

type SavingsWithdrawal struct {
	ID                 string       `json:"id" gorm:"primaryKey;type:varchar(64)"`
	UserID             string       `json:"user_id" gorm:"type:varchar(64);index;not null"`
	CIF                string       `json:"cif" gorm:"type:varchar(30)"`
	CustomerName       string       `json:"customer_name" gorm:"type:varchar(120);not null"`
	PhoneNumber        string       `json:"phone_number" gorm:"type:varchar(30)"`
	SourceAccountNo    string       `json:"source_account_no" gorm:"type:varchar(40);not null"`
	SourceProductName  string       `json:"source_product_name" gorm:"type:varchar(120)"`
	SourceBalance      money.Amount `json:"source_balance" gorm:"type:decimal(15,2);not null"`
	DestBankCode       string       `json:"dest_bank_code" gorm:"type:varchar(32);not null"`
	DestBankName       string       `json:"dest_bank_name" gorm:"type:varchar(100);not null"`
	DestAccountNo      string       `json:"dest_account_no" gorm:"type:varchar(40);not null"`
	DestAccountHolder  string       `json:"dest_account_holder" gorm:"type:varchar(120);not null"`
	NameVerified       bool         `json:"name_verified" gorm:"type:boolean;default:false"`
	VerificationSource string       `json:"verification_source" gorm:"type:varchar(40)"`
	Amount             money.Amount `json:"amount" gorm:"type:decimal(15,2);not null"`
	TransferMethod     string       `json:"transfer_method" gorm:"type:varchar(32);default:'BI_FAST'"`
	AdminFee           money.Amount `json:"admin_fee" gorm:"type:decimal(15,2);not null;default:0"`
	TotalDebit         money.Amount `json:"total_debit" gorm:"type:decimal(15,2);not null;default:0"`
	CustomerNote       string       `json:"customer_note" gorm:"type:varchar(255)"`
	Status             string       `json:"status" gorm:"type:varchar(24);index;default:'PENDING'"`
	AccountingRefNo    string       `json:"accounting_ref_no" gorm:"type:varchar(100)"`
	AccountingNotes    string       `json:"accounting_notes" gorm:"type:text"`
	ProcessedBy        string       `json:"processed_by" gorm:"type:varchar(80)"`
	ProcessedAt        *time.Time   `json:"processed_at"`
	CreatedAt          time.Time    `json:"created_at" gorm:"autoCreateTime;index"`
	UpdatedAt          time.Time    `json:"updated_at" gorm:"autoUpdateTime"`
}

func (SavingsWithdrawal) TableName() string { return "savings_withdrawals" }

type WithdrawalFeeSetting struct {
	Code      string       `json:"code" gorm:"primaryKey;type:varchar(32)"`
	Name      string       `json:"name" gorm:"type:varchar(80);not null"`
	Fee       money.Amount `json:"fee" gorm:"type:decimal(15,2);not null;default:0"`
	Enabled   bool         `json:"enabled" gorm:"type:boolean;default:true"`
	SortOrder int          `json:"sort_order" gorm:"type:int;default:0"`
	UpdatedBy string       `json:"updated_by" gorm:"type:varchar(80)"`
	UpdatedAt time.Time    `json:"updated_at" gorm:"autoUpdateTime"`
}

func (WithdrawalFeeSetting) TableName() string { return "withdrawal_fee_settings" }

var defaultFeeSettings = []WithdrawalFeeSetting{
	{Code: "DMB", Name: "Sesama Bank DMB", Fee: 0, Enabled: true, SortOrder: 1},
	{Code: "BI_FAST", Name: "BI-FAST", Fee: money.Rupiah(2500), Enabled: true, SortOrder: 2},
	{Code: "ONLINE", Name: "Transfer Online", Fee: money.Rupiah(6500), Enabled: true, SortOrder: 3},
	{Code: "SKN", Name: "SKN / LLG", Fee: money.Rupiah(2900), Enabled: true, SortOrder: 4},
	{Code: "RTGS", Name: "RTGS", Fee: money.Rupiah(25000), Enabled: true, SortOrder: 5},
}

type MasterBank struct {
	Code           string        `json:"code" gorm:"primaryKey;type:varchar(32)"`
	Name           string        `json:"name" gorm:"type:varchar(100);not null"`
	Classification string        `json:"classification" gorm:"type:varchar(32);not null;default:'BI_FAST'"`
	CustomFee      *money.Amount `json:"custom_fee" gorm:"type:decimal(15,2)"`
	Enabled        bool          `json:"enabled" gorm:"type:boolean;default:true"`
	SortOrder      int           `json:"sort_order" gorm:"type:int;default:0"`
	UpdatedBy      string        `json:"updated_by" gorm:"type:varchar(80)"`
	UpdatedAt      time.Time     `json:"updated_at" gorm:"autoUpdateTime"`
}

func (MasterBank) TableName() string { return "master_banks" }

type MasterBankView struct {
	MasterBank
	ClassificationName string       `json:"classification_name"`
	EffectiveFee       money.Amount `json:"effective_fee"`
}

var defaultMasterBanks = []MasterBank{
	{Code: "DMB", Name: "Bank DMB (Tabungan DMB)", Classification: "DMB", Enabled: true, SortOrder: 1},
	{Code: "BCA", Name: "BCA", Classification: "BI_FAST", Enabled: true, SortOrder: 2},
	{Code: "BRI", Name: "BRI", Classification: "BI_FAST", Enabled: true, SortOrder: 3},
	{Code: "BNI", Name: "BNI", Classification: "BI_FAST", Enabled: true, SortOrder: 4},
	{Code: "MANDIRI", Name: "Mandiri", Classification: "BI_FAST", Enabled: true, SortOrder: 5},
	{Code: "BSI", Name: "BSI", Classification: "BI_FAST", Enabled: true, SortOrder: 6},
	{Code: "CIMB", Name: "CIMB Niaga", Classification: "BI_FAST", Enabled: true, SortOrder: 7},
	{Code: "DANAMON", Name: "Danamon", Classification: "BI_FAST", Enabled: true, SortOrder: 8},
	{Code: "PERMATA", Name: "Permata", Classification: "BI_FAST", Enabled: true, SortOrder: 9},
}

type PINVerifier func(ctx context.Context, userID, pin, deviceID string) error

type PushNotifier interface {
	PushToUser(userID, notificationID, title, body, category string)
}

type Handler struct {
	db        *gorm.DB
	cbsProv   cbsprovider.CBSProvider
	verifyPIN PINVerifier
	pushSvc   PushNotifier
}

func NewHandler(db *gorm.DB, cbsProv cbsprovider.CBSProvider, verifyPIN PINVerifier, pushSvc PushNotifier) *Handler {
	if db != nil {
		_ = db.AutoMigrate(&SavedBankAccount{}, &SavingsWithdrawal{}, &WithdrawalFeeSetting{}, &MasterBank{})
		ensureDefaultFeeSettings(db)
		ensureDefaultMasterBanks(db)
	}
	return &Handler{
		db:        db,
		cbsProv:   cbsProv,
		verifyPIN: verifyPIN,
		pushSvc:   pushSvc,
	}
}

func ensureDefaultFeeSettings(db *gorm.DB) {
	if db == nil {
		return
	}
	var count int64
	if err := db.Model(&WithdrawalFeeSetting{}).Count(&count).Error; err == nil && count > 0 {
		return
	}
	for _, d := range defaultFeeSettings {
		_ = db.Clauses(clause.OnConflict{DoNothing: true}).Create(&d).Error
	}
}

func ensureDefaultMasterBanks(db *gorm.DB) {
	if db == nil {
		return
	}
	var count int64
	if err := db.Model(&MasterBank{}).Count(&count).Error; err == nil && count > 0 {
		return
	}
	for _, b := range defaultMasterBanks {
		_ = db.Clauses(clause.OnConflict{DoNothing: true}).Create(&b).Error
	}
}

func (h *Handler) loadMasterBanks(ctx context.Context, onlyEnabled bool) []MasterBankView {
	fees := h.loadFeeSettings(ctx, false)
	feeMap := make(map[string]WithdrawalFeeSetting, len(fees))
	for _, f := range fees {
		feeMap[f.Code] = f
	}

	var banks []MasterBank
	if h.db != nil {
		q := h.db.WithContext(ctx).Order("sort_order ASC, name ASC")
		if onlyEnabled {
			q = q.Where("enabled = true")
		}
		_ = q.Find(&banks).Error
	}
	if len(banks) == 0 {
		for _, b := range defaultMasterBanks {
			if onlyEnabled && !b.Enabled {
				continue
			}
			banks = append(banks, b)
		}
	}

	out := make([]MasterBankView, 0, len(banks))
	for _, b := range banks {
		cls, ok := feeMap[b.Classification]
		clsName := b.Classification
		effFee := money.Amount(0)
		if ok {
			clsName = cls.Name
			effFee = cls.Fee
		}
		if b.CustomFee != nil {
			effFee = *b.CustomFee
		}
		out = append(out, MasterBankView{
			MasterBank:         b,
			ClassificationName: clsName,
			EffectiveFee:       effFee,
		})
	}
	return out
}

func (h *Handler) loadFeeSettings(ctx context.Context, onlyEnabled bool) []WithdrawalFeeSetting {
	var list []WithdrawalFeeSetting
	if h.db != nil {
		q := h.db.WithContext(ctx).Order("sort_order ASC")
		if onlyEnabled {
			q = q.Where("enabled = true")
		}
		if err := q.Find(&list).Error; err == nil && len(list) > 0 {
			return list
		}
	}
	out := make([]WithdrawalFeeSetting, 0, len(defaultFeeSettings))
	for _, d := range defaultFeeSettings {
		if onlyEnabled && !d.Enabled {
			continue
		}
		out = append(out, d)
	}
	return out
}

var nonAlnumSpace = regexp.MustCompile(`[^a-z0-9\s]+`)
var multiSpace = regexp.MustCompile(`\s+`)

func normalizeHolderName(s string) string {
	s = strings.ToLower(strings.TrimSpace(s))
	s = nonAlnumSpace.ReplaceAllString(s, " ")
	s = multiSpace.ReplaceAllString(s, " ")
	return strings.TrimSpace(s)
}

func isHolderNameMatch(a, b string) bool {
	na := normalizeHolderName(a)
	nb := normalizeHolderName(b)
	return na != "" && nb != "" && na == nb
}

func (h *Handler) findOwnedSavings(ctx context.Context, cif, accountNo string) (*domain.CBSSavingsAccountItem, error) {
	if h.cbsProv == nil {
		return nil, errors.New("layanan CBS tidak tersedia")
	}
	list, err := h.cbsProv.GetSavingsAccountsByCIF(ctx, cif)
	if err != nil {
		return nil, err
	}
	target := strings.TrimSpace(accountNo)
	for i := range list {
		if strings.TrimSpace(list[i].NomorRekening) == target {
			return &list[i], nil
		}
	}
	return nil, errors.New("rekening tabungan sumber tidak ditemukan atau bukan milik Anda")
}

func availableSavingsBalance(srcAcc *domain.CBSSavingsAccountItem) money.Amount {
	if srcAcc == nil {
		return 0
	}
	avail := srcAcc.Saldo - srcAcc.SaldoBlokir
	if avail < 0 {
		return 0
	}
	return avail
}

func (h *Handler) InquireAccount(c *gin.Context) {
	var in struct {
		SourceAccountNo   string `json:"source_account_no" binding:"required"`
		BankCode          string `json:"bank_code" binding:"required"`
		BankName          string `json:"bank_name"`
		AccountNumber     string `json:"account_number" binding:"required"`
		AccountHolderName string `json:"account_holder_name"`
	}
	if err := c.ShouldBindJSON(&in); err != nil {
		response.Error(c, http.StatusBadRequest, "Data cek rekening belum lengkap", "01", nil)
		return
	}

	userID := c.GetString(middleware.CtxUserID)
	var user model.User
	if err := h.db.WithContext(c.Request.Context()).Where("id = ?", userID).First(&user).Error; err != nil {
		response.Error(c, http.StatusNotFound, "Data nasabah tidak ditemukan", "01", nil)
		return
	}

	srcAcc, err := h.findOwnedSavings(c.Request.Context(), user.CIF.String(), in.SourceAccountNo)
	if err != nil {
		response.Error(c, http.StatusBadRequest, err.Error(), "01", nil)
		return
	}

	bankCode := strings.ToUpper(strings.TrimSpace(in.BankCode))
	bankName := strings.TrimSpace(in.BankName)
	if bankName == "" {
		bankName = bankCode
	}
	accNo := strings.TrimSpace(in.AccountNumber)
	if len(accNo) < 5 {
		response.Error(c, http.StatusBadRequest, "Nomor rekening tujuan minimal 5 digit", "01", nil)
		return
	}

	ownerName := strings.TrimSpace(user.FullName.String())
	if h.cbsProv == nil {
		response.Error(c, http.StatusServiceUnavailable, "Layanan verifikasi rekening bank dari CBS belum tersedia", "CBS_INQUIRY_UNAVAILABLE", nil)
		return
	}

	inq, err := h.cbsProv.InquireBankAccount(c.Request.Context(), bankCode, accNo)
	if err != nil || inq == nil || strings.TrimSpace(inq.AccountHolderName) == "" {
		if errors.Is(err, cbsprovider.ErrAccountNotFound) {
			response.Error(c, http.StatusNotFound, "Nomor rekening tujuan tidak ditemukan di bank tujuan", "01", nil)
			return
		}
		response.Error(c, http.StatusServiceUnavailable, "API verifikasi nama rekening bank dari CBS belum tersedia. Cek rekening sementara dinonaktifkan demi keamanan.", "CBS_INQUIRY_UNAVAILABLE", nil)
		return
	}

	holderName := strings.TrimSpace(inq.AccountHolderName)
	source := strings.TrimSpace(inq.Source)
	if source == "" {
		source = "CBS_INQUIRY"
	}

	matched := isHolderNameMatch(holderName, ownerName)
	mismatchReason := ""
	if !matched {
		mismatchReason = fmt.Sprintf("Nama pemilik rekening (%s) harus sama dengan pemilik tabungan (%s).", holderName, ownerName)
	}

	response.Success(c, "Hasil verifikasi rekening tujuan", gin.H{
		"source_account_no":   srcAcc.NomorRekening,
		"source_product_name": srcAcc.NamaProduk,
		"available_balance":   availableSavingsBalance(srcAcc),
		"owner_name":          ownerName,
		"bank_code":           bankCode,
		"bank_name":           bankName,
		"account_number":      accNo,
		"account_holder_name": holderName,
		"is_name_match":       matched,
		"inquiry_available":   true,
		"verification_source": source,
		"mismatch_reason":     mismatchReason,
	})
}

func (h *Handler) ListSavedAccounts(c *gin.Context) {
	userID := c.GetString(middleware.CtxUserID)
	var list []SavedBankAccount
	if err := h.db.WithContext(c.Request.Context()).
		Where("user_id = ?", userID).
		Order("updated_at DESC").
		Find(&list).Error; err != nil {
		response.Error(c, http.StatusInternalServerError, "Gagal memuat daftar rekening tersimpan", "99", nil)
		return
	}
	response.Success(c, "Daftar rekening tersimpan", list)
}

func (h *Handler) CreateSavedAccount(c *gin.Context) {
	var in struct {
		BankCode          string `json:"bank_code" binding:"required"`
		BankName          string `json:"bank_name" binding:"required"`
		AccountNumber     string `json:"account_number" binding:"required"`
		AccountHolderName string `json:"account_holder_name"`
		PIN               string `json:"pin" binding:"required"`
	}
	if err := c.ShouldBindJSON(&in); err != nil {
		response.Error(c, http.StatusBadRequest, "Data pendaftaran rekening tujuan tidak lengkap", "01", nil)
		return
	}

	userID := c.GetString(middleware.CtxUserID)
	deviceID := c.GetString(middleware.CtxDeviceID)

	var user model.User
	if err := h.db.WithContext(c.Request.Context()).Where("id = ?", userID).First(&user).Error; err != nil {
		response.Error(c, http.StatusNotFound, "Data nasabah tidak ditemukan", "01", nil)
		return
	}

	if h.verifyPIN == nil {
		response.Error(c, http.StatusInternalServerError, "Verifikasi PIN tidak tersedia", "99", nil)
		return
	}
	if err := h.verifyPIN(c.Request.Context(), user.ID, in.PIN, deviceID); err != nil {
		response.Error(c, http.StatusForbidden, err.Error(), "PIN_INVALID", nil)
		return
	}

	bankCode := strings.ToUpper(strings.TrimSpace(in.BankCode))
	bankName := strings.TrimSpace(in.BankName)
	accNo := strings.TrimSpace(in.AccountNumber)
	if len(accNo) < 5 {
		response.Error(c, http.StatusBadRequest, "Nomor rekening tujuan minimal 5 digit", "01", nil)
		return
	}

	if h.cbsProv == nil {
		response.Error(c, http.StatusServiceUnavailable, "Layanan verifikasi rekening bank dari CBS belum tersedia", "CBS_INQUIRY_UNAVAILABLE", nil)
		return
	}

	inq, err := h.cbsProv.InquireBankAccount(c.Request.Context(), bankCode, accNo)
	if err != nil || inq == nil || strings.TrimSpace(inq.AccountHolderName) == "" {
		if errors.Is(err, cbsprovider.ErrAccountNotFound) {
			response.Error(c, http.StatusBadRequest, "Nomor rekening tujuan tidak ditemukan di bank tujuan", "01", nil)
			return
		}
		response.Error(c, http.StatusServiceUnavailable, "API verifikasi nama rekening bank dari CBS belum tersedia. Pendaftaran rekening sementara dinonaktifkan demi keamanan.", "CBS_INQUIRY_UNAVAILABLE", nil)
		return
	}

	holderName := strings.TrimSpace(inq.AccountHolderName)
	if !isHolderNameMatch(holderName, user.FullName.String()) {
		response.Error(c, http.StatusBadRequest, fmt.Sprintf("Nama pemilik rekening tujuan (%s) harus sama dengan pemilik tabungan (%s)", holderName, user.FullName), "NAME_MISMATCH", nil)
		return
	}

	saved := SavedBankAccount{
		ID:                uuid.NewString(),
		UserID:            user.ID,
		BankCode:          bankCode,
		BankName:          bankName,
		AccountNumber:     accNo,
		AccountHolderName: holderName,
		NameMatched:       true,
	}
	if err := h.db.WithContext(c.Request.Context()).Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "user_id"}, {Name: "bank_code"}, {Name: "account_number"}},
		DoUpdates: clause.AssignmentColumns([]string{"bank_name", "account_holder_name", "name_matched", "updated_at"}),
	}).Create(&saved).Error; err != nil {
		response.Error(c, http.StatusInternalServerError, "Gagal menyimpan rekening tujuan", "99", nil)
		return
	}

	var stored SavedBankAccount
	_ = h.db.WithContext(c.Request.Context()).
		Where("user_id = ? AND bank_code = ? AND account_number = ?", user.ID, bankCode, accNo).
		First(&stored).Error
	if stored.ID != "" {
		saved = stored
	}

	response.Success(c, "Rekening tujuan berhasil didaftarkan", saved)
}

func (h *Handler) DeleteSavedAccount(c *gin.Context) {
	userID := c.GetString(middleware.CtxUserID)
	id := strings.TrimSpace(c.Param("id"))
	res := h.db.WithContext(c.Request.Context()).Where("id = ? AND user_id = ?", id, userID).Delete(&SavedBankAccount{})
	if res.Error != nil {
		response.Error(c, http.StatusInternalServerError, "Gagal menghapus rekening tersimpan", "99", nil)
		return
	}
	if res.RowsAffected == 0 {
		response.Error(c, http.StatusNotFound, "Rekening tersimpan tidak ditemukan", "01", nil)
		return
	}
	response.Success(c, "Rekening tersimpan berhasil dihapus", gin.H{"id": id})
}

func (h *Handler) CreateWithdrawal(c *gin.Context) {
	var in struct {
		SourceAccountNo   string       `json:"source_account_no" binding:"required"`
		DestBankCode      string       `json:"dest_bank_code" binding:"required"`
		DestBankName      string       `json:"dest_bank_name" binding:"required"`
		DestAccountNo     string       `json:"dest_account_no" binding:"required"`
		DestAccountHolder string       `json:"dest_account_holder"`
		Amount            money.Amount `json:"amount" binding:"required"`
		TransferMethod    string       `json:"transfer_method"`
		Note              string       `json:"note"`
		SaveAccount       bool         `json:"save_account"`
		PIN               string       `json:"pin" binding:"required"`
	}
	if err := c.ShouldBindJSON(&in); err != nil {
		response.Error(c, http.StatusBadRequest, "Data penarikan tabungan tidak lengkap", "01", nil)
		return
	}

	userID := c.GetString(middleware.CtxUserID)
	deviceID := c.GetString(middleware.CtxDeviceID)

	var user model.User
	if err := h.db.WithContext(c.Request.Context()).Where("id = ?", userID).First(&user).Error; err != nil {
		response.Error(c, http.StatusNotFound, "Data nasabah tidak ditemukan", "01", nil)
		return
	}

	if h.verifyPIN == nil {
		response.Error(c, http.StatusInternalServerError, "Verifikasi PIN tidak tersedia", "99", nil)
		return
	}
	if err := h.verifyPIN(c.Request.Context(), user.ID, in.PIN, deviceID); err != nil {
		response.Error(c, http.StatusForbidden, err.Error(), "PIN_INVALID", nil)
		return
	}

	if in.Amount <= 0 {
		response.Error(c, http.StatusBadRequest, "Nominal penarikan harus lebih dari 0", "01", nil)
		return
	}

	srcAcc, err := h.findOwnedSavings(c.Request.Context(), user.CIF.String(), in.SourceAccountNo)
	if err != nil {
		response.Error(c, http.StatusBadRequest, err.Error(), "01", nil)
		return
	}
	availBal := availableSavingsBalance(srcAcc)
	if in.Amount > availBal {
		response.Error(c, http.StatusBadRequest, "Nominal penarikan melebihi saldo tersedia pada tabungan Anda", "01", nil)
		return
	}

	bankCode := strings.ToUpper(strings.TrimSpace(in.DestBankCode))
	bankName := strings.TrimSpace(in.DestBankName)
	destAccNo := strings.TrimSpace(in.DestAccountNo)
	if len(destAccNo) < 5 {
		response.Error(c, http.StatusBadRequest, "Nomor rekening tujuan tidak valid", "01", nil)
		return
	}

	methodCode := strings.ToUpper(strings.TrimSpace(in.TransferMethod))
	var selectedBank *MasterBankView
	for _, b := range h.loadMasterBanks(c.Request.Context(), true) {
		if b.Code == bankCode {
			copyB := b
			selectedBank = &copyB
			break
		}
	}

	if methodCode == "" && selectedBank != nil {
		methodCode = selectedBank.Classification
	}
	if bankCode == "DMB" {
		methodCode = "DMB"
	} else if methodCode == "" {
		methodCode = "BI_FAST"
	}

	var adminFee money.Amount
	if selectedBank != nil && selectedBank.CustomFee != nil && methodCode == selectedBank.Classification {
		adminFee = *selectedBank.CustomFee
	} else {
		var feeCfg *WithdrawalFeeSetting
		for _, s := range h.loadFeeSettings(c.Request.Context(), true) {
			if s.Code == methodCode {
				copyItem := s
				feeCfg = &copyItem
				break
			}
		}
		if feeCfg == nil {
			response.Error(c, http.StatusBadRequest, "Klasifikasi / metode transfer tidak tersedia atau sedang dinonaktifkan", "01", nil)
			return
		}
		adminFee = feeCfg.Fee
	}
	if adminFee < 0 {
		adminFee = 0
	}
	totalDebit := in.Amount + adminFee
	if totalDebit > availBal {
		response.Error(c, http.StatusBadRequest, "Total penarikan termasuk biaya admin melebihi saldo tersedia pada tabungan Anda", "01", nil)
		return
	}

	var registered SavedBankAccount
	if err := h.db.WithContext(c.Request.Context()).
		Where("user_id = ? AND bank_code = ? AND account_number = ? AND name_matched = true", user.ID, bankCode, destAccNo).
		First(&registered).Error; err != nil {
		response.Error(c, http.StatusBadRequest, "Rekening tujuan belum terdaftar. Daftarkan rekening tujuan terlebih dahulu.", "ACCOUNT_NOT_REGISTERED", nil)
		return
	}

	if h.cbsProv == nil {
		response.Error(c, http.StatusServiceUnavailable, "Layanan verifikasi rekening bank dari CBS belum tersedia", "CBS_INQUIRY_UNAVAILABLE", nil)
		return
	}
	inq, err := h.cbsProv.InquireBankAccount(c.Request.Context(), bankCode, destAccNo)
	if err != nil || inq == nil || strings.TrimSpace(inq.AccountHolderName) == "" {
		if errors.Is(err, cbsprovider.ErrAccountNotFound) {
			response.Error(c, http.StatusBadRequest, "Nomor rekening tujuan tidak ditemukan di bank tujuan", "01", nil)
			return
		}
		response.Error(c, http.StatusServiceUnavailable, "API verifikasi nama rekening bank dari CBS belum tersedia. Penarikan tabungan sementara dinonaktifkan demi keamanan.", "CBS_INQUIRY_UNAVAILABLE", nil)
		return
	}

	holderName := strings.TrimSpace(inq.AccountHolderName)
	verificationSource := strings.TrimSpace(inq.Source)
	if verificationSource == "" {
		verificationSource = "CBS_INQUIRY"
	}
	if !isHolderNameMatch(holderName, user.FullName.String()) {
		response.Error(c, http.StatusBadRequest, fmt.Sprintf("Nama pemilik rekening tujuan (%s) harus sama dengan pemilik tabungan (%s)", holderName, user.FullName), "NAME_MISMATCH", nil)
		return
	}

	note := strings.TrimSpace(in.Note)
	if len(note) > 255 {
		note = note[:255]
	}

	w := SavingsWithdrawal{
		ID:                 uuid.NewString(),
		UserID:             user.ID,
		CIF:                user.CIF.String(),
		CustomerName:       user.FullName.String(),
		PhoneNumber:        user.PhoneNumber.String(),
		SourceAccountNo:    srcAcc.NomorRekening,
		SourceProductName:  srcAcc.NamaProduk,
		SourceBalance:      availBal,
		DestBankCode:       bankCode,
		DestBankName:       bankName,
		DestAccountNo:      destAccNo,
		DestAccountHolder:  holderName,
		NameVerified:       true,
		VerificationSource: verificationSource,
		Amount:             in.Amount,
		TransferMethod:     methodCode,
		AdminFee:           adminFee,
		TotalDebit:         totalDebit,
		CustomerNote:       note,
		Status:             "PENDING",
	}

	if err := h.db.WithContext(c.Request.Context()).Create(&w).Error; err != nil {
		response.Error(c, http.StatusInternalServerError, "Gagal menyimpan pengajuan penarikan tabungan", "99", nil)
		return
	}

	if in.SaveAccount {
		saved := SavedBankAccount{
			ID:                uuid.NewString(),
			UserID:            user.ID,
			BankCode:          bankCode,
			BankName:          bankName,
			AccountNumber:     destAccNo,
			AccountHolderName: holderName,
			NameMatched:       true,
		}
		_ = h.db.WithContext(c.Request.Context()).Clauses(clause.OnConflict{
			Columns:   []clause.Column{{Name: "user_id"}, {Name: "bank_code"}, {Name: "account_number"}},
			DoUpdates: clause.AssignmentColumns([]string{"bank_name", "account_holder_name", "name_matched", "updated_at"}),
		}).Create(&saved).Error
	}

	adminnotif.NotifyAdminsAsync(
		h.db,
		"Pengajuan Penarikan Tabungan Baru",
		fmt.Sprintf("%s mengajukan penarikan tabungan ke %s (%s).", user.FullName, bankName, destAccNo),
		"withdrawals",
	)

	response.Success(c, "Pengajuan penarikan tabungan berhasil dikirim ke tim Akunting", w)
}

func (h *Handler) ListMyWithdrawals(c *gin.Context) {
	userID := c.GetString(middleware.CtxUserID)
	var list []SavingsWithdrawal
	if err := h.db.WithContext(c.Request.Context()).
		Where("user_id = ?", userID).
		Order("created_at DESC").
		Limit(50).
		Find(&list).Error; err != nil {
		response.Error(c, http.StatusInternalServerError, "Gagal memuat riwayat penarikan tabungan", "99", nil)
		return
	}
	response.Success(c, "Riwayat penarikan tabungan", list)
}

func (h *Handler) AdminListWithdrawals(c *gin.Context) {
	status := strings.ToUpper(strings.TrimSpace(c.Query("status")))
	q := h.db.WithContext(c.Request.Context()).Model(&SavingsWithdrawal{})
	if status != "" && status != "ALL" {
		q = q.Where("status = ?", status)
	}
	var list []SavingsWithdrawal
	if err := q.Order("created_at DESC").Limit(100).Find(&list).Error; err != nil {
		response.Error(c, http.StatusInternalServerError, "Gagal memuat daftar penarikan tabungan", "99", nil)
		return
	}
	response.Success(c, "Daftar pengajuan penarikan tabungan", list)
}

func (h *Handler) processSingleWithdrawal(ctx context.Context, id, status, refNo, notes, adminID, adminActor, ip string) (*SavingsWithdrawal, error) {
	status = strings.ToUpper(strings.TrimSpace(status))
	if status != "PROCESSED" && status != "REJECTED" {
		return nil, errors.New("status harus PROCESSED atau REJECTED")
	}
	refNo = strings.TrimSpace(refNo)
	notes = strings.TrimSpace(notes)
	if status == "PROCESSED" && refNo == "" {
		return nil, errors.New("nomor referensi transfer akunting wajib diisi")
	}
	if status == "REJECTED" && notes == "" {
		return nil, errors.New("alasan penolakan wajib diisi")
	}

	var w SavingsWithdrawal
	if err := h.db.WithContext(ctx).Where("id = ?", strings.TrimSpace(id)).First(&w).Error; err != nil {
		return nil, errors.New("pengajuan penarikan tabungan tidak ditemukan")
	}
	if w.Status != "PENDING" {
		return nil, fmt.Errorf("pengajuan sudah berstatus %s", w.Status)
	}

	now := time.Now()
	w.Status = status
	w.AccountingRefNo = refNo
	w.AccountingNotes = notes
	w.ProcessedBy = adminActor
	w.ProcessedAt = &now

	if err := h.db.WithContext(ctx).Save(&w).Error; err != nil {
		return nil, errors.New("gagal menyimpan proses penarikan tabungan")
	}

	var title, body string
	if status == "PROCESSED" {
		title = "Penarikan Tabungan Diproses"
		body = fmt.Sprintf("Pengajuan penarikan tabungan ke %s (%s) telah diproses oleh Akunting. Ref: %s", w.DestBankName, w.DestAccountNo, refNo)
	} else {
		title = "Penarikan Tabungan Ditolak"
		body = fmt.Sprintf("Pengajuan penarikan tabungan ke %s (%s) ditolak: %s", w.DestBankName, w.DestAccountNo, notes)
	}

	notif := model.Notification{
		ID:       uuid.NewString(),
		UserID:   w.UserID,
		Title:    title,
		Message:  body,
		Category: "TRANSACTION",
	}
	_ = h.db.WithContext(ctx).Create(&notif).Error

	if h.pushSvc != nil {
		h.pushSvc.PushToUser(w.UserID, notif.ID, title, body, "TRANSACTION")
	}

	_ = h.db.WithContext(ctx).Create(&model.AuditLog{
		ActorType: "ADMIN",
		ActorID:   adminID,
		ActorName: adminActor,
		Action:    "WITHDRAWAL_" + status,
		Target:    w.ID,
		Status:    "SUCCESS",
		IPAddress: ip,
		Details:   fmt.Sprintf("by=%s ref=%s notes=%s", adminActor, refNo, notes),
	}).Error

	return &w, nil
}

func (h *Handler) AdminProcessWithdrawal(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	var in struct {
		Status          string `json:"status" binding:"required"`
		AccountingRefNo string `json:"accounting_ref_no"`
		AccountingNotes string `json:"accounting_notes"`
	}
	if err := c.ShouldBindJSON(&in); err != nil {
		response.Error(c, http.StatusBadRequest, "Data proses akunting tidak valid", "01", nil)
		return
	}

	adminActor := strings.TrimSpace(c.GetString(middleware.CtxAdminUsername))
	if adminActor == "" {
		adminActor = c.GetString(middleware.CtxAdminRole)
	}

	w, err := h.processSingleWithdrawal(
		c.Request.Context(),
		id,
		in.Status,
		in.AccountingRefNo,
		in.AccountingNotes,
		c.GetString(middleware.CtxAdminID),
		adminActor,
		c.ClientIP(),
	)
	if err != nil {
		response.Error(c, http.StatusBadRequest, err.Error(), "01", nil)
		return
	}

	response.Success(c, "Status penarikan tabungan diperbarui", w)
}

func (h *Handler) AdminBulkProcessWithdrawals(c *gin.Context) {
	var in struct {
		Items []struct {
			ID              string `json:"id"`
			Status          string `json:"status"`
			AccountingRefNo string `json:"accounting_ref_no"`
			AccountingNotes string `json:"accounting_notes"`
		} `json:"items" binding:"required"`
	}
	if err := c.ShouldBindJSON(&in); err != nil || len(in.Items) == 0 {
		response.Error(c, http.StatusBadRequest, "Daftar baris proses akunting kosong atau tidak valid", "01", nil)
		return
	}
	if len(in.Items) > 500 {
		response.Error(c, http.StatusBadRequest, "Maksimal 500 baris per upload", "01", nil)
		return
	}

	adminActor := strings.TrimSpace(c.GetString(middleware.CtxAdminUsername))
	if adminActor == "" {
		adminActor = c.GetString(middleware.CtxAdminRole)
	}
	adminID := c.GetString(middleware.CtxAdminID)
	ip := c.ClientIP()

	processed := 0
	skipped := 0
	var errs []string

	for idx, item := range in.Items {
		id := strings.TrimSpace(item.ID)
		st := strings.ToUpper(strings.TrimSpace(item.Status))
		if id == "" || st == "" || st == "PENDING" {
			skipped++
			continue
		}
		if _, err := h.processSingleWithdrawal(c.Request.Context(), id, st, item.AccountingRefNo, item.AccountingNotes, adminID, adminActor, ip); err != nil {
			errs = append(errs, fmt.Sprintf("Baris %d (%s): %s", idx+1, id, err.Error()))
			continue
		}
		processed++
	}

	response.Success(c, fmt.Sprintf("%d pengajuan diproses, %d dilewati", processed, skipped), gin.H{
		"processed_count": processed,
		"skipped_count":   skipped,
		"failed_count":    len(errs),
		"errors":          errs,
	})
}

func (h *Handler) ListTransferMethods(c *gin.Context) {
	list := h.loadFeeSettings(c.Request.Context(), true)
	response.Success(c, "Daftar metode & biaya admin penarikan", list)
}

func (h *Handler) AdminGetFeeSettings(c *gin.Context) {
	list := h.loadFeeSettings(c.Request.Context(), false)
	response.Success(c, "Pengaturan biaya admin penarikan", list)
}

func (h *Handler) AdminUpdateFeeSettings(c *gin.Context) {
	var in struct {
		Methods []struct {
			Code    string       `json:"code" binding:"required"`
			Name    string       `json:"name"`
			Fee     money.Amount `json:"fee"`
			Enabled bool         `json:"enabled"`
		} `json:"methods" binding:"required"`
	}
	if err := c.ShouldBindJSON(&in); err != nil || len(in.Methods) == 0 {
		response.Error(c, http.StatusBadRequest, "Data pengaturan biaya admin tidak valid", "01", nil)
		return
	}

	adminActor := strings.TrimSpace(c.GetString(middleware.CtxAdminUsername))
	if adminActor == "" {
		adminActor = c.GetString(middleware.CtxAdminRole)
	}
	now := time.Now()

	for idx, m := range in.Methods {
		code := strings.ToUpper(strings.TrimSpace(m.Code))
		if code == "" {
			continue
		}
		if m.Fee < 0 {
			response.Error(c, http.StatusBadRequest, fmt.Sprintf("Biaya untuk %s tidak boleh negatif", code), "01", nil)
			return
		}
		name := strings.TrimSpace(m.Name)
		if name == "" {
			name = code
		}
		item := WithdrawalFeeSetting{
			Code:      code,
			Name:      name,
			Fee:       m.Fee,
			Enabled:   m.Enabled,
			SortOrder: idx + 1,
			UpdatedBy: adminActor,
			UpdatedAt: now,
		}
		if err := h.db.WithContext(c.Request.Context()).Clauses(clause.OnConflict{
			Columns:   []clause.Column{{Name: "code"}},
			DoUpdates: clause.AssignmentColumns([]string{"name", "fee", "enabled", "sort_order", "updated_by", "updated_at"}),
		}).Create(&item).Error; err != nil {
			response.Error(c, http.StatusInternalServerError, "Gagal menyimpan pengaturan biaya admin", "99", nil)
			return
		}
	}

	_ = h.db.WithContext(c.Request.Context()).Create(&model.AuditLog{
		ActorType: "ADMIN",
		ActorID:   c.GetString(middleware.CtxAdminID),
		ActorName: adminActor,
		Action:    "WITHDRAWAL_FEE_SETTINGS_UPDATED",
		Target:    "withdrawal_fee_settings",
		Status:    "SUCCESS",
		IPAddress: c.ClientIP(),
		Details:   fmt.Sprintf("updated=%d methods by=%s", len(in.Methods), adminActor),
	}).Error

	response.Success(c, "Pengaturan biaya admin penarikan berhasil disimpan", h.loadFeeSettings(c.Request.Context(), false))
}

func (h *Handler) AdminUpsertFeeSetting(c *gin.Context) {
	var in struct {
		Code      string       `json:"code" binding:"required"`
		Name      string       `json:"name" binding:"required"`
		Fee       money.Amount `json:"fee"`
		Enabled   bool         `json:"enabled"`
		SortOrder int          `json:"sort_order"`
	}
	if err := c.ShouldBindJSON(&in); err != nil {
		response.Error(c, http.StatusBadRequest, "Data klasifikasi biaya tidak lengkap", "01", nil)
		return
	}
	code := strings.ToUpper(strings.TrimSpace(in.Code))
	name := strings.TrimSpace(in.Name)
	if code == "" || name == "" || in.Fee < 0 {
		response.Error(c, http.StatusBadRequest, "Kode, nama klasifikasi, dan biaya valid wajib diisi", "01", nil)
		return
	}
	adminActor := strings.TrimSpace(c.GetString(middleware.CtxAdminUsername))
	if adminActor == "" {
		adminActor = c.GetString(middleware.CtxAdminRole)
	}
	item := WithdrawalFeeSetting{
		Code:      code,
		Name:      name,
		Fee:       in.Fee,
		Enabled:   in.Enabled,
		SortOrder: in.SortOrder,
		UpdatedBy: adminActor,
		UpdatedAt: time.Now(),
	}
	if err := h.db.WithContext(c.Request.Context()).Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "code"}},
		DoUpdates: clause.AssignmentColumns([]string{"name", "fee", "enabled", "sort_order", "updated_by", "updated_at"}),
	}).Create(&item).Error; err != nil {
		response.Error(c, http.StatusInternalServerError, "Gagal menyimpan klasifikasi biaya", "99", nil)
		return
	}
	response.Success(c, "Klasifikasi biaya berhasil disimpan", h.loadFeeSettings(c.Request.Context(), false))
}

func (h *Handler) AdminDeleteFeeSetting(c *gin.Context) {
	code := strings.ToUpper(strings.TrimSpace(c.Param("code")))
	if code == "" {
		response.Error(c, http.StatusBadRequest, "Kode klasifikasi wajib diisi", "01", nil)
		return
	}
	if err := h.db.WithContext(c.Request.Context()).Where("code = ?", code).Delete(&WithdrawalFeeSetting{}).Error; err != nil {
		response.Error(c, http.StatusInternalServerError, "Gagal menghapus klasifikasi biaya", "99", nil)
		return
	}
	response.Success(c, "Klasifikasi biaya dihapus", h.loadFeeSettings(c.Request.Context(), false))
}

func (h *Handler) ListBanks(c *gin.Context) {
	response.Success(c, "Daftar bank tujuan", h.loadMasterBanks(c.Request.Context(), true))
}

func (h *Handler) AdminListBanks(c *gin.Context) {
	response.Success(c, "Daftar master bank", h.loadMasterBanks(c.Request.Context(), false))
}

func (h *Handler) AdminUpsertBank(c *gin.Context) {
	var in struct {
		Code           string        `json:"code" binding:"required"`
		Name           string        `json:"name" binding:"required"`
		Classification string        `json:"classification" binding:"required"`
		CustomFee      *money.Amount `json:"custom_fee"`
		Enabled        bool          `json:"enabled"`
		SortOrder      int           `json:"sort_order"`
	}
	if err := c.ShouldBindJSON(&in); err != nil {
		response.Error(c, http.StatusBadRequest, "Data master bank tidak lengkap", "01", nil)
		return
	}
	code := strings.ToUpper(strings.TrimSpace(in.Code))
	name := strings.TrimSpace(in.Name)
	cls := strings.ToUpper(strings.TrimSpace(in.Classification))
	if code == "" || name == "" || cls == "" {
		response.Error(c, http.StatusBadRequest, "Kode bank, nama bank, dan klasifikasi wajib diisi", "01", nil)
		return
	}
	if in.CustomFee != nil && *in.CustomFee < 0 {
		response.Error(c, http.StatusBadRequest, "Biaya khusus bank tidak boleh negatif", "01", nil)
		return
	}

	adminActor := strings.TrimSpace(c.GetString(middleware.CtxAdminUsername))
	if adminActor == "" {
		adminActor = c.GetString(middleware.CtxAdminRole)
	}
	item := MasterBank{
		Code:           code,
		Name:           name,
		Classification: cls,
		CustomFee:      in.CustomFee,
		Enabled:        in.Enabled,
		SortOrder:      in.SortOrder,
		UpdatedBy:      adminActor,
		UpdatedAt:      time.Now(),
	}
	if err := h.db.WithContext(c.Request.Context()).Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "code"}},
		DoUpdates: clause.AssignmentColumns([]string{"name", "classification", "custom_fee", "enabled", "sort_order", "updated_by", "updated_at"}),
	}).Create(&item).Error; err != nil {
		response.Error(c, http.StatusInternalServerError, "Gagal menyimpan master bank", "99", nil)
		return
	}

	_ = h.db.WithContext(c.Request.Context()).Create(&model.AuditLog{
		ActorType: "ADMIN",
		ActorID:   c.GetString(middleware.CtxAdminID),
		ActorName: adminActor,
		Action:    "MASTER_BANK_UPSERT",
		Target:    code,
		Status:    "SUCCESS",
		IPAddress: c.ClientIP(),
		Details:   fmt.Sprintf("name=%s class=%s enabled=%v", name, cls, in.Enabled),
	}).Error

	response.Success(c, "Master bank berhasil disimpan", h.loadMasterBanks(c.Request.Context(), false))
}

func (h *Handler) AdminDeleteBank(c *gin.Context) {
	code := strings.ToUpper(strings.TrimSpace(c.Param("code")))
	if code == "" {
		response.Error(c, http.StatusBadRequest, "Kode bank wajib diisi", "01", nil)
		return
	}
	if err := h.db.WithContext(c.Request.Context()).Where("code = ?", code).Delete(&MasterBank{}).Error; err != nil {
		response.Error(c, http.StatusInternalServerError, "Gagal menghapus bank", "99", nil)
		return
	}
	response.Success(c, "Bank berhasil dihapus dari master", h.loadMasterBanks(c.Request.Context(), false))
}
