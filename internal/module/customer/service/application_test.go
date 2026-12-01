package service

import (
	"context"
	"errors"
	"testing"

	"mbanking-bpr/internal/model"
	"mbanking-bpr/internal/module/customer/repository"
	"mbanking-bpr/pkg/money"

	"gorm.io/gorm"
)

type fakeRepo struct {
	repository.CustomerRepository
	saved []*model.ProductApplication
}

func (f *fakeRepo) DB() *gorm.DB { return nil }
func (f *fakeRepo) GetUserByID(_ context.Context, id string) (*model.User, error) {
	return &model.User{ID: id, CIF: "CIF-A", FullName: "Nasabah A"}, nil
}
func (f *fakeRepo) CreateProductApplication(_ context.Context, app *model.ProductApplication) error {
	f.saved = append(f.saved, app)
	return nil
}
func (f *fakeRepo) CountTodayProductApplications(context.Context, string) (int64, error) {
	return 0, nil
}

func newSvc(repo *fakeRepo) CustomerService {
	verify := func(_ context.Context, _, pin, _ string) error {
		if pin != "246813" {
			return errors.New("PIN transaksi salah (Percobaan 1/5)")
		}
		return nil
	}
	owns := func(_ context.Context, cif, acc string) error {
		if cif == "CIF-A" && acc == "DEP-A" {
			return nil
		}
		return errors.New("bukan milik nasabah")
	}
	return NewCustomerService(repo, verify, owns)
}

func application(ptype, pin, acc string) ProductApplicationInput {
	return ProductApplicationInput{ProductType: ptype, ProductName: "Produk", Amount: money.Rupiah(1_000_000),
		TenorMonths: 12, PIN: pin, AccountNumber: acc, PurposeOrSource: "Rek: 999"}
}

// SEC-03: the PIN is verified by the endpoint that records the application.
func TestApplicationRequiresServerSidePIN(t *testing.T) {
	repo := &fakeRepo{}
	svc := newSvc(repo)
	for _, pin := range []string{"", "000000"} {
		if _, err := svc.CreateProductApplication(context.Background(), "u1", "dev", application("DEPOSITO", pin, "")); !errors.Is(err, ErrPINConfirmation) {
			t.Fatalf("PIN %q harus ditolak, got %v", pin, err)
		}
	}
	if len(repo.saved) != 0 {
		t.Fatal("pengajuan tanpa PIN valid tidak boleh tersimpan")
	}
	if _, err := svc.CreateProductApplication(context.Background(), "u1", "dev", application("DEPOSITO", "246813", "")); err != nil {
		t.Fatalf("PIN benar harus diterima: %v", err)
	}
}

// SEC-03: a disbursement request may only concern the customer's own deposit.
func TestDisbursementRequiresOwnedDeposit(t *testing.T) {
	repo := &fakeRepo{}
	svc := newSvc(repo)
	if _, err := svc.CreateProductApplication(context.Background(), "u1", "dev", application("PENCAIRAN_DEPOSITO", "246813", "")); !errors.Is(err, ErrValidation) {
		t.Fatalf("tanpa nomor deposito harus ditolak, got %v", err)
	}
	if _, err := svc.CreateProductApplication(context.Background(), "u1", "dev", application("PENCAIRAN_DEPOSITO", "246813", "DEP-LAIN")); !errors.Is(err, ErrValidation) {
		t.Fatalf("deposito milik orang lain harus ditolak, got %v", err)
	}
	app, err := svc.CreateProductApplication(context.Background(), "u1", "dev", application("PENCAIRAN_DEPOSITO", "246813", "DEP-A"))
	if err != nil || app == nil || len(repo.saved) != 1 {
		t.Fatalf("deposito sendiri harus diterima: %v", err)
	}
}

func TestApplicationFailsClosedWithoutVerifiers(t *testing.T) {
	svc := NewCustomerService(&fakeRepo{}, nil, nil)
	if _, err := svc.CreateProductApplication(context.Background(), "u1", "dev", application("DEPOSITO", "246813", "")); err == nil {
		t.Fatal("tanpa verifikasi PIN pengajuan harus ditolak")
	}
}
