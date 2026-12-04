package rekey

import (
	"context"
	"fmt"

	"mbanking-bpr/pkg/crypto"

	"gorm.io/gorm"
)

var Columns = []string{"cif", "full_name", "phone_number", "email", "kode_pos", "jenis_kelamin", "agama", "tgl_lahir", "tempat_lahir", "nama_ibu_kandung", "account_number_encrypted"}

type Stats struct {
	Scanned       int
	NeedsRekey    int
	Updated       int
	DecryptErrors int
}

type row struct {
	ID     string
	Values map[string]string
}

func Run(ctx context.Context, db *gorm.DB, apply bool, batchSize int) (Stats, error) {
	var st Stats
	if batchSize <= 0 {
		batchSize = 500
	}
	lastID := ""
	for {
		var ids []string
		q := db.WithContext(ctx).Table("users").Order("id ASC").Limit(batchSize)
		if lastID != "" {
			q = q.Where("id > ?", lastID)
		}
		if err := q.Pluck("id", &ids).Error; err != nil {
			return st, err
		}
		if len(ids) == 0 {
			return st, nil
		}
		for _, id := range ids {
			lastID = id
			st.Scanned++
			var raw map[string]interface{}
			selectCols := append(append([]string{}, Columns...), "cif_hash", "phone_hash")
			if err := db.WithContext(ctx).Table("users").Select(selectCols).Where("id = ?", id).Take(&raw).Error; err != nil {
				return st, err
			}
			updates := map[string]interface{}{}
			for _, col := range Columns {
				v, _ := raw[col].(string)
				if v == "" {
					continue
				}
				pt, err := crypto.DecryptString(v)
				if err != nil {
					st.DecryptErrors++
					continue
				}
				if col == "cif" {
					wantHash := crypto.BlindIndex(pt)
					if cur, _ := raw["cif_hash"].(string); cur != wantHash {
						updates["cif_hash"] = wantHash
					}
				}
				if col == "phone_number" {
					wantHash := crypto.BlindIndex(pt)
					if cur, _ := raw["phone_hash"].(string); cur != wantHash {
						updates["phone_hash"] = wantHash
					}
				}
				if !crypto.NeedsReencryption(v) {
					continue
				}
				enc, err := crypto.EncryptString(pt)
				if err != nil {
					return st, fmt.Errorf("enkripsi gagal: %w", err)
				}
				updates[col] = enc
			}
			if len(updates) == 0 {
				continue
			}
			st.NeedsRekey++
			if apply {
				if err := db.WithContext(ctx).Table("users").Where("id = ?", id).Updates(updates).Error; err != nil {
					return st, err
				}
				st.Updated++
			}
		}
	}
}

// EnsureUsersEncryptedAndIndexed migrates legacy plaintext user PII columns
// to AES-256-GCM (enc:v2:), populates HMAC-SHA256 blind indexes, and drops
// the redundant cif_encrypted column if still present.
func EnsureUsersEncryptedAndIndexed(ctx context.Context, db *gorm.DB) (Stats, error) {
	if db == nil {
		return Stats{}, nil
	}
	stmts := []string{
		`ALTER TABLE users ALTER COLUMN cif TYPE text`,
		`ALTER TABLE users ALTER COLUMN full_name TYPE text`,
		`ALTER TABLE users ALTER COLUMN phone_number TYPE text`,
		`ALTER TABLE users ALTER COLUMN kode_pos TYPE text`,
		`ALTER TABLE users ALTER COLUMN jenis_kelamin TYPE text`,
		`ALTER TABLE users ALTER COLUMN agama TYPE text`,
		`ALTER TABLE users ADD COLUMN IF NOT EXISTS cif_hash character varying(64) NOT NULL DEFAULT ''`,
		`ALTER TABLE users ADD COLUMN IF NOT EXISTS phone_hash character varying(64) NOT NULL DEFAULT ''`,
		`DROP INDEX IF EXISTS idx_users_cif`,
		`DROP INDEX IF EXISTS idx_users_cif_prefix`,
		`DROP INDEX IF EXISTS idx_users_phone_number`,
		`DROP INDEX IF EXISTS idx_users_phone_prefix`,
		`ALTER TABLE users DROP CONSTRAINT IF EXISTS uni_users_cif`,
		`ALTER TABLE users DROP CONSTRAINT IF EXISTS uni_users_phone_number`,
		`CREATE UNIQUE INDEX IF NOT EXISTS idx_users_cif_hash ON users (cif_hash) WHERE cif_hash <> ''`,
		`CREATE UNIQUE INDEX IF NOT EXISTS idx_users_phone_hash ON users (phone_hash) WHERE phone_hash <> ''`,
		`ALTER TABLE users DROP COLUMN IF EXISTS cif_encrypted`,
		`DROP INDEX IF EXISTS idx_users_username`,
		`DROP INDEX IF EXISTS idx_users_username_lower`,
		`ALTER TABLE users DROP COLUMN IF EXISTS username`,
	}
	for _, s := range stmts {
		_ = db.WithContext(ctx).Exec(s).Error
	}
	return Run(ctx, db, true, 500)
}
