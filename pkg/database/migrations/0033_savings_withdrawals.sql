-- 0033_savings_withdrawals.sql
CREATE TABLE IF NOT EXISTS saved_bank_accounts (
    id                  varchar(64) PRIMARY KEY,
    user_id             varchar(64) NOT NULL,
    bank_code           varchar(32) NOT NULL,
    bank_name           varchar(100) NOT NULL,
    account_number      varchar(40) NOT NULL,
    account_holder_name varchar(120) NOT NULL,
    name_matched        boolean NOT NULL DEFAULT false,
    created_at          timestamptz NOT NULL DEFAULT now(),
    updated_at          timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_saved_bank_accounts_user_id ON saved_bank_accounts (user_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_saved_bank_accounts_unique ON saved_bank_accounts (user_id, bank_code, account_number);

CREATE TABLE IF NOT EXISTS savings_withdrawals (
    id                  varchar(64) PRIMARY KEY,
    user_id             varchar(64) NOT NULL,
    cif                 varchar(30),
    customer_name       varchar(120) NOT NULL,
    phone_number        varchar(30),
    source_account_no   varchar(40) NOT NULL,
    source_product_name varchar(120),
    source_balance      decimal(15,2) NOT NULL DEFAULT 0,
    dest_bank_code      varchar(32) NOT NULL,
    dest_bank_name      varchar(100) NOT NULL,
    dest_account_no     varchar(40) NOT NULL,
    dest_account_holder varchar(120) NOT NULL,
    name_verified       boolean NOT NULL DEFAULT false,
    verification_source varchar(40),
    amount              decimal(15,2) NOT NULL,
    customer_note       varchar(255),
    status              varchar(24) NOT NULL DEFAULT 'PENDING',
    accounting_ref_no   varchar(100),
    accounting_notes    text,
    processed_by        varchar(80),
    processed_at        timestamptz,
    created_at          timestamptz NOT NULL DEFAULT now(),
    updated_at          timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_savings_withdrawals_user_id ON savings_withdrawals (user_id);
CREATE INDEX IF NOT EXISTS idx_savings_withdrawals_status ON savings_withdrawals (status);
CREATE INDEX IF NOT EXISTS idx_savings_withdrawals_created_at ON savings_withdrawals (created_at);

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'mbanking_app') THEN
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE saved_bank_accounts TO mbanking_app;
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE savings_withdrawals TO mbanking_app;
  END IF;
END $$;
