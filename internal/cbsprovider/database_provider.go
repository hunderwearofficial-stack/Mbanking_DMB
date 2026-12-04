package cbsprovider

import (
	"context"
	"time"

	"mbanking-bpr/internal/domain"
	"mbanking-bpr/internal/model"
	"mbanking-bpr/pkg/crypto"

	"gorm.io/gorm"
)

type DatabaseCBSProvider struct {
	db *gorm.DB
}

func NewDatabaseCBSProvider(db *gorm.DB) *DatabaseCBSProvider {
	return &DatabaseCBSProvider{db: db}
}

func (p *DatabaseCBSProvider) Ping(ctx context.Context) (*domain.CBSHealthStatus, error) {
	return &domain.CBSHealthStatus{
		Connected: true,
		Status:    "OK",
		Code:      10000,
		Message:   "Database CBS Engine Active",
		Timestamp: time.Now().Format(time.RFC3339),
	}, nil
}

func (p *DatabaseCBSProvider) RefreshToken(ctx context.Context) error {
	return nil
}

func (p *DatabaseCBSProvider) RegistrationCheck(ctx context.Context, accountNumber string) (*domain.CBSRegistrationCheckData, error) {
	if p.db == nil {
		return nil, ErrAccountNotFound
	}
	var acc model.Account
	if err := p.db.WithContext(ctx).Where("account_number = ?", accountNumber).First(&acc).Error; err != nil {
		return nil, ErrAccountNotFound
	}
	var user model.User
	if err := p.db.WithContext(ctx).Where("id = ?", acc.UserID).First(&user).Error; err != nil {
		return nil, ErrAccountNotFound
	}
	return &domain.CBSRegistrationCheckData{
		CIF:       user.CIF.String(),
		NoHP:      user.PhoneNumber.String(),
		Terdaftar: user.PasswordHash != "",
	}, nil
}

func (p *DatabaseCBSProvider) RegistrationComplete(ctx context.Context, accountNumber string) (*domain.CBSRegistrationCompleteData, error) {
	if p.db == nil {
		return nil, ErrAccountNotFound
	}
	var acc model.Account
	if err := p.db.WithContext(ctx).Where("account_number = ?", accountNumber).First(&acc).Error; err != nil {
		return nil, ErrAccountNotFound
	}
	var user model.User
	if err := p.db.WithContext(ctx).Where("id = ?", acc.UserID).First(&user).Error; err != nil {
		return nil, ErrAccountNotFound
	}
	return &domain.CBSRegistrationCompleteData{
		CIF:       user.CIF.String(),
		Terdaftar: true,
	}, nil
}

func (p *DatabaseCBSProvider) GetCustomerByCIF(ctx context.Context, cifNumber string) (*domain.CBSNasabahData, error) {
	if p.db == nil {
		return nil, ErrAccountNotFound
	}
	var user model.User
	if err := p.db.WithContext(ctx).Where("cif_hash = ?", crypto.BlindIndex(cifNumber)).First(&user).Error; err != nil {
		return nil, ErrAccountNotFound
	}
	return &domain.CBSNasabahData{
		CIF:   user.CIF.String(),
		Nama:  user.FullName.String(),
		NoHP:  user.PhoneNumber.String(),
		Email: string(user.Email),
	}, nil
}

func (p *DatabaseCBSProvider) GetSavingsAccountsByCIF(ctx context.Context, cifNumber string) ([]domain.CBSSavingsAccountItem, error) {
	if p.db == nil {
		return nil, ErrAccountNotFound
	}
	var user model.User
	if err := p.db.WithContext(ctx).Preload("Accounts").Where("cif_hash = ?", crypto.BlindIndex(cifNumber)).First(&user).Error; err != nil {
		return nil, ErrAccountNotFound
	}
	var items []domain.CBSSavingsAccountItem
	for _, acc := range user.Accounts {
		items = append(items, domain.CBSSavingsAccountItem{
			NomorRekening:  acc.AccountNumber,
			Nama:           user.FullName.String(),
			ProdukTabungan: acc.AccountType,
			Saldo:          acc.Balance,
		})
	}
	return items, nil
}

func (p *DatabaseCBSProvider) GetBalance(ctx context.Context, accountNo string) (*domain.BalanceResponse, error) {
	if p.db == nil {
		return nil, ErrAccountNotFound
	}

	var account model.Account
	err := p.db.WithContext(ctx).
		Where("account_number = ?", accountNo).
		First(&account).Error
	if err != nil {
		return nil, ErrAccountNotFound
	}

	if account.Status != model.AccountStatusActive {
		return nil, ErrInactiveAccount
	}

	return &domain.BalanceResponse{
		AccountNumber:    account.AccountNumber,
		HolderName:       account.HolderName,
		ProductCode:      account.ProductCode,
		AccountType:      account.AccountType,
		Balance:          account.Balance,
		MinimumBalance:   account.MinimumBalance,
		BlockedBalance:   account.BlockedBalance,
		EffectiveBalance: account.EffectiveBalance,
		Status:           account.Status,
		UpdatedAt:        account.UpdatedAt,
	}, nil
}

func (p *DatabaseCBSProvider) GetMutations(ctx context.Context, cifNumber, accountNo string, startDate, endDate string, limit int) ([]domain.Mutation, error) {
	if p.db == nil {
		return []domain.Mutation{}, nil
	}

	limit = ClampProviderLimit(limit)

	var rows []model.Mutation
	query := p.db.WithContext(ctx).
		Where("account_number = ?", accountNo).
		Order("created_at DESC").
		Limit(limit)

	if startDate != "" {
		if start, err := time.ParseInLocation("2006-01-02", startDate, BankLocation); err == nil {
			query = query.Where("created_at >= ?", start)
		}
	}
	if endDate != "" {
		if end, err := time.ParseInLocation("2006-01-02", endDate, BankLocation); err == nil {
			query = query.Where("created_at < ?", end.AddDate(0, 0, 1))
		}
	}

	if err := query.Find(&rows).Error; err != nil {
		return nil, err
	}

	return rows, nil
}

func (p *DatabaseCBSProvider) GetLoanAccountsByCIF(ctx context.Context, cifNumber string) ([]domain.DMBLoanAccountItem, error) {
	return []domain.DMBLoanAccountItem{}, nil
}

func (p *DatabaseCBSProvider) GetLoanAccountDetail(ctx context.Context, cifNumber, accountNo string) (*domain.DMBLoanAccountDetail, error) {
	return nil, ErrAccountNotFound
}

func (p *DatabaseCBSProvider) GetLoanAccountKKM(ctx context.Context, cifNumber, accountNo string) (*domain.DMBLoanKKM, error) {
	return nil, ErrAccountNotFound
}

func (p *DatabaseCBSProvider) GetLoanMutations(ctx context.Context, cifNumber, accountNo, startDate, endDate string, limit int) ([]domain.Mutation, error) {
	return []domain.Mutation{}, nil
}

func (p *DatabaseCBSProvider) GetDepositAccountsByCIF(ctx context.Context, cifNumber string) ([]domain.DMBDepositAccountItem, error) {
	return []domain.DMBDepositAccountItem{}, nil
}

func (p *DatabaseCBSProvider) GetDepositAccountDetail(ctx context.Context, cifNumber, accountNo string) (*domain.DMBDepositAccountDetail, error) {
	return nil, ErrAccountNotFound
}

func (p *DatabaseCBSProvider) GetDepositMutations(ctx context.Context, cifNumber, accountNo, startDate, endDate string, limit int) ([]domain.Mutation, error) {
	return []domain.Mutation{}, nil
}

func (p *DatabaseCBSProvider) GetProductsCatalog(ctx context.Context) (*domain.DMBProductsCatalog, error) {
	return nil, ErrCBSUnavailable
}

func (p *DatabaseCBSProvider) InquireBankAccount(ctx context.Context, bankCode, accountNumber string) (*domain.BankAccountInquiry, error) {
	if p.db == nil {
		return nil, ErrCBSUnavailable
	}
	var acc model.Account
	if err := p.db.WithContext(ctx).Where("account_number = ?", accountNumber).First(&acc).Error; err != nil {
		return nil, ErrCBSUnavailable
	}
	var user model.User
	if err := p.db.WithContext(ctx).Where("id = ?", acc.UserID).First(&user).Error; err != nil {
		return nil, ErrAccountNotFound
	}
	return &domain.BankAccountInquiry{
		BankCode:          bankCode,
		AccountNumber:     accountNumber,
		AccountHolderName: user.FullName.String(),
		Source:            "CBS_INQUIRY",
	}, nil
}
