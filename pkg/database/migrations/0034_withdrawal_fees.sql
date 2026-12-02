-- 0034_withdrawal_fees.sql
ALTER TABLE savings_withdrawals ADD COLUMN IF NOT EXISTS transfer_method varchar(32) NOT NULL DEFAULT 'BI_FAST';
ALTER TABLE savings_withdrawals ADD COLUMN IF NOT EXISTS admin_fee decimal(15,2) NOT NULL DEFAULT 0;
ALTER TABLE savings_withdrawals ADD COLUMN IF NOT EXISTS total_debit decimal(15,2) NOT NULL DEFAULT 0;

CREATE TABLE IF NOT EXISTS withdrawal_fee_settings (
    code       varchar(32) PRIMARY KEY,
    name       varchar(80) NOT NULL,
    fee        decimal(15,2) NOT NULL DEFAULT 0,
    enabled    boolean NOT NULL DEFAULT true,
    sort_order int NOT NULL DEFAULT 0,
    updated_by varchar(80),
    updated_at timestamptz NOT NULL DEFAULT now()
);

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'mbanking_app') THEN
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE withdrawal_fee_settings TO mbanking_app;
  END IF;
END $$;
