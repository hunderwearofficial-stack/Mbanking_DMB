-- Rollback 0026..0031 (run with the schema owner role, newest first; after a verified backup).
--
-- WARNING: this removes data created by these features (notification read marks, helpdesk
-- FAQ/inquiries, e-KYC submissions incl. pending reviews and new-account bookings, CS call
-- history, menu analytics). Export what must be kept (e.g. e-KYC decisions, call history as
-- audit evidence) before running it. Run only together with a rollback of the application
-- release that introduced these tables. Approval of the data owner is required.
--
-- 0028 (rebrand) only updated display texts in app_configs and is intentionally not
-- reverted: the previous texts are not stored; restore them from the backoffice if needed.
BEGIN;

-- 0031
DROP TABLE IF EXISTS menu_visit_logs;
DROP TABLE IF EXISTS cs_voice_calls;

-- 0030 + 0029
DROP TABLE IF EXISTS ekyc_submissions;

-- 0027
DROP TABLE IF EXISTS helpdesk_inquiries;
DROP TABLE IF EXISTS helpdesk_faqs;

-- 0026
DROP TABLE IF EXISTS notification_reads;

DELETE FROM schema_migrations WHERE version IN (26, 27, 28, 29, 30, 31);

COMMIT;
