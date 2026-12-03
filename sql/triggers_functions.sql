-- Группы LTV описывают соотношение долга и стоимости жилья, не риск отказа.
CREATE OR REPLACE FUNCTION hmda.ltv_band(p_ltv numeric)
RETURNS text LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF p_ltv IS NULL THEN RETURN 'нет данных'; END IF;
    IF p_ltv < 80 THEN RETURN 'ниже 80%'; END IF;
    IF p_ltv <= 100 THEN RETURN '80-100%'; END IF;
    RETURN 'выше 100%';
END;
$$;

-- Получить категорию LTV по техническому номеру заявки.
CREATE OR REPLACE FUNCTION hmda.ltv_band_for_application(p_application_id bigint)
RETURNS text LANGUAGE plpgsql STABLE AS $$
DECLARE result text;
BEGIN
    SELECT hmda.ltv_band(reported_ltv) INTO result
    FROM hmda.property WHERE application_id = p_application_id;
    RETURN COALESCE(result, 'нет данных');
END;
$$;

-- Проверка новых и исправляемых записей; исходные значения остаются в CSV.
CREATE OR REPLACE FUNCTION hmda.check_application_amount()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.loan_amount <= 0 THEN
        RAISE EXCEPTION 'Сумма заявки должна быть положительной';
    END IF;
    IF NEW.interest_rate < 0 THEN
        RAISE EXCEPTION 'Процентная ставка не может быть отрицательной';
    END IF;
    RETURN NEW;
END;
$$;

-- Только администратор может исправить запись; изменение попадёт в аудит.
CREATE OR REPLACE FUNCTION hmda.reject_source_change()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF current_user <> 'hmda_admin' THEN
        RAISE EXCEPTION 'Изменять исходные записи может только администратор'
            USING ERRCODE = '42501';
    END IF;
    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION hmda.write_audit()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, hmda AS $$
BEGIN
    INSERT INTO hmda.audit_log (actor, table_name, operation, old_row, new_row)
    VALUES (session_user, TG_TABLE_SCHEMA || '.' || TG_TABLE_NAME, TG_OP,
            CASE WHEN TG_OP IN ('UPDATE', 'DELETE') THEN to_jsonb(OLD) END,
            CASE WHEN TG_OP IN ('INSERT', 'UPDATE') THEN to_jsonb(NEW) END);
    RETURN NULL;
END;
$$;

CREATE OR REPLACE TRIGGER application_amount_check
BEFORE INSERT OR UPDATE ON hmda.application
FOR EACH ROW EXECUTE FUNCTION hmda.check_application_amount();

CREATE OR REPLACE TRIGGER application_immutable
BEFORE UPDATE OR DELETE ON hmda.application
FOR EACH ROW EXECUTE FUNCTION hmda.reject_source_change();

CREATE OR REPLACE TRIGGER property_immutable
BEFORE UPDATE OR DELETE ON hmda.property
FOR EACH ROW EXECUTE FUNCTION hmda.reject_source_change();

CREATE OR REPLACE TRIGGER applicant_attributes_immutable
BEFORE UPDATE OR DELETE ON hmda.applicant_attributes
FOR EACH ROW EXECUTE FUNCTION hmda.reject_source_change();

CREATE OR REPLACE TRIGGER application_audit
AFTER INSERT OR UPDATE OR DELETE ON hmda.application
FOR EACH ROW EXECUTE FUNCTION hmda.write_audit();

CREATE OR REPLACE TRIGGER property_audit
AFTER INSERT OR UPDATE OR DELETE ON hmda.property
FOR EACH ROW EXECUTE FUNCTION hmda.write_audit();

CREATE OR REPLACE TRIGGER applicant_attributes_audit
AFTER INSERT OR UPDATE OR DELETE ON hmda.applicant_attributes
FOR EACH ROW EXECUTE FUNCTION hmda.write_audit();
