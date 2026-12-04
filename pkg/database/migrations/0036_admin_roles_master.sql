-- 0036_admin_roles_master.sql
CREATE TABLE IF NOT EXISTS admin_roles (
    code          varchar(40) PRIMARY KEY,
    name          varchar(80) NOT NULL,
    description   text NOT NULL DEFAULT '',
    allowed_menus text NOT NULL DEFAULT '["dashboard"]',
    is_system     boolean NOT NULL DEFAULT false,
    created_at    timestamptz NOT NULL DEFAULT now(),
    updated_at    timestamptz NOT NULL DEFAULT now()
);

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'mbanking_app') THEN
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE admin_roles TO mbanking_app;
  END IF;
END $$;
