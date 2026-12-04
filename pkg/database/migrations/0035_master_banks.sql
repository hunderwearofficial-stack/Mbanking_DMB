-- 0035_master_banks.sql
CREATE TABLE IF NOT EXISTS master_banks (
    code           varchar(32) PRIMARY KEY,
    name           varchar(100) NOT NULL,
    classification varchar(32) NOT NULL DEFAULT 'BI_FAST',
    custom_fee     decimal(15,2),
    enabled        boolean NOT NULL DEFAULT true,
    sort_order     int NOT NULL DEFAULT 0,
    updated_by     varchar(80),
    updated_at     timestamptz NOT NULL DEFAULT now()
);

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'mbanking_app') THEN
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE master_banks TO mbanking_app;
  END IF;
END $$;
