-- Migration 0038: Hapus kolom username dari tabel users karena login & aktivasi nasabah
-- sepenuhnya memakai No. HP terenkripsi (phone_hash).

DROP INDEX IF EXISTS idx_users_username;
DROP INDEX IF EXISTS idx_users_username_lower;
ALTER TABLE users DROP COLUMN IF EXISTS username;
