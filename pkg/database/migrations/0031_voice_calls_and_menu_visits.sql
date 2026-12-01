-- 0031_voice_calls_and_menu_visits.sql
-- BUG-07: cs_voice_calls and menu_visit_logs were only created by a runtime AutoMigrate whose
-- error was ignored. The application role has no DDL rights, so on a least-privilege
-- database the tables never existed and call history / analytics failed silently.
-- Additive only (IF NOT EXISTS): an environment where AutoMigrate already created them keeps
-- its rows.

CREATE TABLE IF NOT EXISTS cs_voice_calls (
    id               varchar(64)  PRIMARY KEY,
    customer_user_id varchar(64),
    customer_name    varchar(150),
    customer_cif     varchar(64),
    status           varchar(24),
    answered_by_id   varchar(64),
    answered_by_name varchar(100),
    answered_by_role varchar(40),
    closed_by_id     varchar(64),
    closed_by_name   varchar(100),
    resolution_note  text,
    recording_path   varchar(255),
    duration_seconds bigint,
    started_at       timestamptz,
    answered_at      timestamptz,
    ended_at         timestamptz,
    created_at       timestamptz,
    updated_at       timestamptz
);
CREATE INDEX IF NOT EXISTS idx_cs_voice_calls_customer_user_id ON cs_voice_calls (customer_user_id);
CREATE INDEX IF NOT EXISTS idx_cs_voice_calls_status ON cs_voice_calls (status);
CREATE INDEX IF NOT EXISTS idx_cs_voice_calls_created_at ON cs_voice_calls (created_at);

CREATE TABLE IF NOT EXISTS menu_visit_logs (
    id         varchar(64)  PRIMARY KEY,
    user_id    varchar(64),
    menu_key   varchar(64),
    menu_label varchar(120),
    created_at timestamptz
);
CREATE INDEX IF NOT EXISTS idx_menu_visit_logs_user_id ON menu_visit_logs (user_id);
CREATE INDEX IF NOT EXISTS idx_menu_visit_logs_menu_key ON menu_visit_logs (menu_key);
CREATE INDEX IF NOT EXISTS idx_menu_visit_logs_created_at ON menu_visit_logs (created_at);

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'mbanking_app') THEN
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE cs_voice_calls TO mbanking_app;
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE menu_visit_logs TO mbanking_app;
  END IF;
END $$;
