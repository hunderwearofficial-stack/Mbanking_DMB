-- 0032_faq_change_approval.sql
-- SEC-11: chatbot FAQ changes go through maker-checker (approval kind FAQ_CHANGE).
-- Constraint change only; no data is modified.
ALTER TABLE approval_requests DROP CONSTRAINT IF EXISTS approval_requests_kind_check;
ALTER TABLE approval_requests ADD CONSTRAINT approval_requests_kind_check
    CHECK (kind IN ('CONFIG_SECURITY', 'DEVICE_RESET', 'CUSTOMER_UNBLOCK', 'BANNER_PUBLISH', 'ADMIN_MANAGE', 'FAQ_CHANGE'));
