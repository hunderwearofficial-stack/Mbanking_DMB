package service

import (
	"context"
	"errors"
	"fmt"
	"mbanking-bpr/pkg/money"
	"regexp"
	"strings"

	"mbanking-bpr/internal/audit"
	"mbanking-bpr/internal/model"
	"mbanking-bpr/internal/module/customer/repository"
	"mbanking-bpr/internal/notification"
)

var (
	ErrValidation       = errors.New("data tidak valid")
	ErrCustomerNotFound = errors.New("data nasabah tidak ditemukan")
)

type ProductApplicationInput struct {
	ProductType     string       `json:"product_type"`
	ProductName     string       `json:"product_name"`
	Amount          money.Amount `json:"amount"`
	TenorMonths     int          `json:"tenor_months"`
	InterestRate    string       `json:"interest_rate"`
	EstimatedReturn money.Amount `json:"estimated_return"`
	PurposeOrSource string       `json:"purpose_or_source"`
	// PIN confirms the application on the server (SEC-03): the app no longer "checks" the PIN
	// through a separate call that the API itself never required.
	PIN string `json:"pin"`
	// AccountNumber: the deposit to disburse (PENCAIRAN_DEPOSITO), checked for ownership.
	AccountNumber string `json:"account_number"`
}

// ErrPINConfirmation: a wrong or missing PIN (message from the PIN verifier).
var ErrPINConfirmation = errors.New("konfirmasi PIN gagal")

// PINVerifier checks the customer's PIN with the shared lockout policy.
type PINVerifier func(ctx context.Context, userID, pin, deviceID string) error

// DepositOwnership reports nil when the deposit account belongs to the CIF.
type DepositOwnership func(ctx context.Context, cif, accountNo string) error

type CustomerService interface {
	ListNotifications(ctx context.Context, userID string, limit int) ([]model.Notification, error)
	MarkNotificationsRead(ctx context.Context, userID string) error

	CreateProductApplication(ctx context.Context, userID, deviceID string, in ProductApplicationInput) (*model.ProductApplication, error)
	ListProductApplications(ctx context.Context, userID string) ([]model.ProductApplication, error)
}

type customerService struct {
	repo        repository.CustomerRepository
	verifyPIN   PINVerifier
	ownsDeposit DepositOwnership
}

// NewCustomerService: verifyPIN and ownsDeposit are required in production wiring; without
// them product applications are refused (fail closed).
func NewCustomerService(repo repository.CustomerRepository, verifyPIN PINVerifier, ownsDeposit DepositOwnership) CustomerService {
	return &customerService{repo: repo, verifyPIN: verifyPIN, ownsDeposit: ownsDeposit}
}

func limitLen(s string, n int) string {
	s = strings.TrimSpace(s)
	if len(s) > n {
		return s[:n]
	}
	return s
}

func (s *customerService) ListNotifications(ctx context.Context, userID string, limit int) ([]model.Notification, error) {
	return s.repo.ListNotifications(ctx, userID, limit)
}

func (s *customerService) MarkNotificationsRead(ctx context.Context, userID string) error {
	return s.repo.MarkNotificationsRead(ctx, userID)
}

// illustrativeRate keeps only a plain rate figure sent by the app ("6.25% p.a.",
// "1,25% flat/bln") and labels it as the app's illustration. The bank has no rate master on
// this server yet, so the value is informative for the officer, never an agreed rate
// (audit MA-07).
var rateFigure = regexp.MustCompile(`^[0-9]{1,2}([.,][0-9]{1,3})?\s?%\s?(p\.?a\.?|flat/bln|/bln|/thn|per tahun|per bulan)?$`)

func illustrativeRate(raw string) string {
	raw = strings.TrimSpace(strings.TrimSuffix(strings.TrimSpace(raw), "(ilustrasi)"))
	if raw == "" || !rateFigure.MatchString(strings.ToLower(raw)) {
		return ""
	}
	return "Ilustrasi aplikasi: " + raw
}

func (s *customerService) CreateProductApplication(ctx context.Context, userID, deviceID string, in ProductApplicationInput) (*model.ProductApplication, error) {
	user, err := s.repo.GetUserByID(ctx, userID)
	if err != nil || user == nil {
		return nil, ErrCustomerNotFound
	}
	// SEC-03: the PIN is verified here, by the endpoint that records the application.
	if s.verifyPIN == nil {
		return nil, fmt.Errorf("%w: verifikasi PIN tidak tersedia", ErrValidation)
	}
	if err := s.verifyPIN(ctx, user.ID, in.PIN, deviceID); err != nil {
		return nil, fmt.Errorf("%w: %s", ErrPINConfirmation, err.Error())
	}
	ptype := strings.ToUpper(strings.TrimSpace(in.ProductType))
	if ptype == "DEPOSIT" {
		ptype = "DEPOSITO"
	}
	if ptype == "LOAN" || ptype == "KREDIT" {
		ptype = "PINJAMAN"
	}
	if ptype == "SAVINGS" {
		ptype = "TABUNGAN"
	}
	if ptype != "DEPOSITO" && ptype != "PINJAMAN" && ptype != "PENCAIRAN_DEPOSITO" && ptype != "TABUNGAN" {
		return nil, fmt.Errorf("%w: jenis produk harus DEPOSITO, PINJAMAN, TABUNGAN, atau PENCAIRAN_DEPOSITO", ErrValidation)
	}
	if ptype == "PENCAIRAN_DEPOSITO" {
		// SEC-03: a disbursement request may only concern a deposit of this customer.
		acc := strings.TrimSpace(in.AccountNumber)
		if acc == "" {
			return nil, fmt.Errorf("%w: nomor rekening deposito wajib diisi", ErrValidation)
		}
		if s.ownsDeposit == nil {
			return nil, fmt.Errorf("%w: verifikasi kepemilikan deposito tidak tersedia", ErrValidation)
		}
		if err := s.ownsDeposit(ctx, user.CIF, acc); err != nil {
			audit.Record(ctx, s.repo.DB(), "NASABAH", user.ID, user.FullName, "DISBURSEMENT_FOREIGN_DEPOSIT_REFUSED", acc, "DANGER", deviceID, "Pengajuan pencairan untuk deposito yang bukan milik nasabah ditolak")
			return nil, fmt.Errorf("%w: rekening deposito tidak terdaftar atas nama Anda", ErrValidation)
		}
		in.PurposeOrSource = "Deposito " + acc + " | " + in.PurposeOrSource
	}
	if in.Amount <= 0 || in.Amount > money.Rupiah(100_000_000_000) || in.TenorMonths <= 0 || in.TenorMonths > 360 {
		return nil, fmt.Errorf("%w: nominal/tenor tidak valid", ErrValidation)
	}
	if in.EstimatedReturn < 0 || in.EstimatedReturn > in.Amount*2 {
		in.EstimatedReturn = 0 // implausible app estimate is dropped rather than recorded
	}
	name := limitLen(in.ProductName, 100)
	if name == "" {
		return nil, fmt.Errorf("%w: nama produk wajib diisi", ErrValidation)
	}
	// Pembatasan pengajuan maksimal 2 kali dalam satu hari (di-reset setiap hari WIB).
	todayCount, countErr := s.repo.CountTodayProductApplications(ctx, user.ID)
	if countErr == nil && todayCount >= 2 {
		return nil, fmt.Errorf("%w: batas pengajuan maksimal 2 kali dalam sehari telah tercapai. Silakan ajukan kembali besok", ErrValidation)
	}
	app := &model.ProductApplication{
		UserID: user.ID, CIF: user.CIF, FullName: user.FullName, PhoneNumber: user.PhoneNumber,
		ProductType: ptype, ProductName: name, Amount: in.Amount, TenorMonths: in.TenorMonths,
		InterestRate: limitLen(illustrativeRate(in.InterestRate), 50), EstimatedReturn: in.EstimatedReturn,
		PurposeOrSource: limitLen(in.PurposeOrSource, 255),
	}
	if err := s.repo.CreateProductApplication(ctx, app); err != nil {
		return nil, err
	}
	if ptype == "PENCAIRAN_DEPOSITO" {
		audit.Record(ctx, s.repo.DB(), "NASABAH", user.ID, user.FullName, "SUBMIT_DEPOSIT_DISBURSEMENT", app.ProductName, "SUCCESS", user.DeviceID,
			fmt.Sprintf("Pengajuan pencairan deposito %s sebesar %s (%s)", app.ProductName, money.FormatIDR(app.Amount), app.PurposeOrSource))
		notification.CreateAndPush(ctx, s.repo.DB(), user.ID, "Pengajuan Pencairan Deposito Diterima",
			fmt.Sprintf("Pengajuan pencairan %s sebesar %s telah diterima dan sedang diproses petugas Bank DMB.", app.ProductName, money.FormatIDR(app.Amount)), notification.CategoryInfo)
	} else {
		audit.Record(ctx, s.repo.DB(), "NASABAH", user.ID, user.FullName, "SUBMIT_PRODUCT_APPLICATION", app.ProductName, "SUCCESS", user.DeviceID,
			fmt.Sprintf("Pengajuan %s sebesar %s (Tenor %d bulan)", app.ProductName, money.FormatIDR(app.Amount), app.TenorMonths))
		notification.CreateAndPush(ctx, s.repo.DB(), user.ID, "Pengajuan "+app.ProductName+" Diterima",
			fmt.Sprintf("Pengajuan %s sebesar %s (Tenor %d bulan) telah diterima. Petugas Bank DMB akan segera menindaklanjuti.", app.ProductName, money.FormatIDR(app.Amount), app.TenorMonths), notification.CategoryInfo)
	}
	return app, nil
}

func (s *customerService) ListProductApplications(ctx context.Context, userID string) ([]model.ProductApplication, error) {
	return s.repo.ListProductApplications(ctx, userID)
}
