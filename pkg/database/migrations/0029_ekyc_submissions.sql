-- 0029_ekyc_submissions.sql
-- Tabel antrean Assisted e-KYC (foto e-KTP & selfie liveness terenkripsi sementara).
-- Foto otomatis dihapus permanen (SET NULL) setelah petugas CS memutuskan APPROVED/REJECTED
-- atau melewati batas waktu retensi sementara (expires_at).

CREATE TABLE IF NOT EXISTS ekyc_submissions (
    id               uuid PRIMARY KEY,
    session_id       varchar(64) NOT NULL,
    user_id          varchar(60) NOT NULL DEFAULT '',
    cif              varchar(30) NOT NULL DEFAULT '',
    full_name        varchar(100) NOT NULL DEFAULT '',
    phone_number     varchar(30) NOT NULL DEFAULT '',
    nik_ocr_enc      text NOT NULL DEFAULT '',
    nik_masked       varchar(32) NOT NULL DEFAULT '',
    ocr_name         varchar(120) NOT NULL DEFAULT '',
    liveness_passed  boolean NOT NULL DEFAULT false,
    liveness_prompt  varchar(64) NOT NULL DEFAULT '',
    ktp_image_enc    text,
    selfie_image_enc text,
    status           varchar(20) NOT NULL DEFAULT 'PENDING',
    reviewed_by      varchar(100) NOT NULL DEFAULT '',
    reviewed_at      timestamptz,
    review_notes     varchar(500) NOT NULL DEFAULT '',
    images_purged_at timestamptz,
    expires_at       timestamptz NOT NULL DEFAULT (now() + interval '24 hours'),
    created_at       timestamptz NOT NULL DEFAULT now(),
    updated_at       timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_ekyc_submissions_session_id ON ekyc_submissions (session_id);
CREATE INDEX IF NOT EXISTS idx_ekyc_submissions_status_created ON ekyc_submissions (status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_ekyc_submissions_user_id ON ekyc_submissions (user_id);

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'mbanking_app') THEN
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE ekyc_submissions TO mbanking_app;
  END IF;
END $$;
