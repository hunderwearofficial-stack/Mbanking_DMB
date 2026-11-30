-- 0030_new_account_onboarding.sql
-- Memperluas tabel ekyc_submissions untuk mendukung pendaftaran & penjadwalan kunjungan
-- pembukaan rekening baru (tanpa auto-generate nomor rekening sebelum tatap muka/verifikasi cabang).

ALTER TABLE ekyc_submissions
    ADD COLUMN IF NOT EXISTS submission_type varchar(24) NOT NULL DEFAULT 'ACTIVATION',
    ADD COLUMN IF NOT EXISTS booking_code    varchar(32) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS product_code    varchar(32) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS product_name    varchar(120) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS branch_name     varchar(120) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS visit_date      varchar(32) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS visit_slot      varchar(48) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS email           varchar(120) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS kyc_job         varchar(80) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS kyc_income      varchar(80) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS kyc_source      varchar(80) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS kyc_purpose     varchar(120) NOT NULL DEFAULT '';

CREATE INDEX IF NOT EXISTS idx_ekyc_submissions_type_status ON ekyc_submissions (submission_type, status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_ekyc_submissions_booking_code ON ekyc_submissions (booking_code);
