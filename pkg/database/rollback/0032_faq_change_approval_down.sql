-- Rollback 0032 (schema owner). NOT VALID keeps FAQ_CHANGE requests already stored as
-- audit evidence; new rows are checked against the previous list.
BEGIN;
ALTER TABLE approval_requests DROP CONSTRAINT IF EXISTS approval_requests_kind_check;
ALTER TABLE approval_requests ADD CONSTRAINT approval_requests_kind_check
    CHECK (kind IN ('CONFIG_SECURITY', 'DEVICE_RESET', 'CUSTOMER_UNBLOCK', 'BANNER_PUBLISH', 'ADMIN_MANAGE')) NOT VALID;
DELETE FROM schema_migrations WHERE version = 32;
COMMIT;
