-- Создать после сохранения планов из benchmark.sql без этих индексов.
CREATE INDEX idx_application_lei ON hmda.application (lei);
CREATE INDEX idx_application_denial
    ON hmda.application (state_code, action_code, denial_reason_1);
CREATE INDEX idx_application_type_action
    ON hmda.application (loan_type_code, action_code);
CREATE INDEX idx_applicant_income
    ON hmda.applicant_attributes (income_thousands DESC, application_id)
    WHERE income_thousands >= 0;

ANALYZE hmda.application;
ANALYZE hmda.property;
ANALYZE hmda.applicant_attributes;
