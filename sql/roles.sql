-- Групповые роли: реальные логины назначает администратор отдельно.
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'hmda_analyst') THEN
        EXECUTE 'CREATE ROLE hmda_analyst NOLOGIN';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'hmda_operator') THEN
        EXECUTE 'CREATE ROLE hmda_operator NOLOGIN';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'hmda_committee') THEN
        EXECUTE 'CREATE ROLE hmda_committee NOLOGIN';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'hmda_admin') THEN
        EXECUTE 'CREATE ROLE hmda_admin NOLOGIN';
    END IF;
END $$;

REVOKE ALL ON SCHEMA hmda FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA hmda FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA hmda FROM PUBLIC;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA hmda FROM PUBLIC;

GRANT USAGE ON SCHEMA hmda TO
    hmda_analyst, hmda_operator, hmda_committee, hmda_admin;

-- Аналитик получает только агрегаты и справочники.
GRANT SELECT ON hmda.v_state_decisions, hmda.mv_lender_outcomes,
    hmda.state, hmda.county, hmda.action_type,
    hmda.loan_type, hmda.loan_purpose TO hmda_analyst;

-- Оператор сверяет исходные заявки и готовит новые загрузки.
GRANT SELECT ON hmda.source_batch, hmda.lender, hmda.state,
    hmda.county, hmda.action_type, hmda.loan_type,
    hmda.loan_purpose, hmda.application TO hmda_operator;

-- Комитет читает заявку, обеспечение и данные о доходе.
GRANT SELECT ON hmda.source_batch, hmda.lender, hmda.state,
    hmda.county, hmda.action_type, hmda.loan_type,
    hmda.loan_purpose, hmda.application, hmda.property,
    hmda.applicant_attributes, hmda.v_state_decisions,
    hmda.mv_lender_outcomes TO hmda_committee;
GRANT EXECUTE ON FUNCTION hmda.ltv_band(numeric) TO hmda_committee;
GRANT EXECUTE ON FUNCTION hmda.ltv_band_for_application(bigint) TO hmda_committee;

-- Администратор обслуживает данные; журнал ему доступен только на чтение.
GRANT ALL PRIVILEGES ON hmda.source_batch, hmda.lender, hmda.state,
    hmda.county, hmda.action_type, hmda.loan_type, hmda.loan_purpose,
    hmda.application, hmda.property, hmda.applicant_attributes TO hmda_admin;
GRANT SELECT ON hmda.audit_log, hmda.v_state_decisions,
    hmda.mv_lender_outcomes TO hmda_admin;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA hmda TO hmda_admin;
GRANT EXECUTE ON FUNCTION hmda.ltv_band(numeric) TO hmda_admin;
GRANT EXECUTE ON FUNCTION hmda.ltv_band_for_application(bigint) TO hmda_admin;
