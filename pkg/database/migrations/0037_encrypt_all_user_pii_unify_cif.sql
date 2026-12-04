-- Migration 0037: Enkripsi seluruh PII nasabah pada tabel users & hapus kolom duplikat cif_encrypted.
-- Blind index HMAC-SHA256 (cif_hash, phone_hash) digunakan untuk lookup eksak & constraint UNIQUE.

ALTER TABLE users ALTER COLUMN cif TYPE text;
ALTER TABLE users ALTER COLUMN full_name TYPE text;
ALTER TABLE users ALTER COLUMN phone_number TYPE text;
ALTER TABLE users ALTER COLUMN kode_pos TYPE text;
ALTER TABLE users ALTER COLUMN jenis_kelamin TYPE text;
ALTER TABLE users ALTER COLUMN agama TYPE text;

ALTER TABLE users ADD COLUMN IF NOT EXISTS cif_hash character varying(64) NOT NULL DEFAULT '';
ALTER TABLE users ADD COLUMN IF NOT EXISTS phone_hash character varying(64) NOT NULL DEFAULT '';

DROP INDEX IF EXISTS idx_users_cif;
DROP INDEX IF EXISTS idx_users_cif_prefix;
DROP INDEX IF EXISTS idx_users_phone_number;
DROP INDEX IF EXISTS idx_users_phone_prefix;
ALTER TABLE users DROP CONSTRAINT IF EXISTS uni_users_cif;
ALTER TABLE users DROP CONSTRAINT IF EXISTS uni_users_phone_number;

CREATE UNIQUE INDEX IF NOT EXISTS idx_users_cif_hash ON users (cif_hash) WHERE cif_hash <> '';
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_phone_hash ON users (phone_hash) WHERE phone_hash <> '';

ALTER TABLE users DROP COLUMN IF EXISTS cif_encrypted;
