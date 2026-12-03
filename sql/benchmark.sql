-- Запустить до indexes.sql и после него на одной и той же базе.
-- Статистику ANALYZE соберите до перезапуска выделенного сервера.
-- Перезапуск очищает shared_buffers, но не кэш ОС. Сохраните полные планы.

-- B1 = Q1: пять заявок с наибольшим указанным доходом.
EXPLAIN (ANALYZE, BUFFERS)
WITH top_income AS (
    SELECT application_id, income_thousands
    FROM hmda.applicant_attributes
    WHERE income_thousands >= 0
    ORDER BY income_thousands DESC, application_id
    LIMIT 5
)
SELECT a.application_id, a.state_code, t.income_thousands,
       a.loan_amount, p.property_value
FROM top_income AS t
JOIN hmda.application AS a ON a.application_id = t.application_id
LEFT JOIN hmda.property AS p ON p.application_id = a.application_id
ORDER BY t.income_thousands DESC, a.application_id;

-- B2 = Q3: решения одного кредитора.
EXPLAIN (ANALYZE, BUFFERS)
SELECT l.lei, count(*) AS applications,
       count(*) FILTER (WHERE a.action_code = 1) AS originated,
       count(*) FILTER (WHERE a.action_code = 3) AS denied
FROM hmda.application AS a
JOIN hmda.lender AS l ON l.lei = a.lei
WHERE l.lei = (SELECT min(lei) FROM hmda.lender)
GROUP BY l.lei
ORDER BY l.lei;

-- B3 = Q4: отказ по причине 1 в Калифорнии.
EXPLAIN (ANALYZE, BUFFERS)
SELECT a.state_code, a.denial_reason_1, count(*) AS denials
FROM hmda.application AS a
WHERE a.state_code = 'CA' AND a.action_code = 3
  AND a.denial_reason_1 = '1'
GROUP BY a.state_code, a.denial_reason_1;

-- B4 = Q5: выданные кредиты USDA.
EXPLAIN (ANALYZE, BUFFERS)
SELECT a.state_code, t.description AS loan_type, p.description AS purpose,
       count(*) AS originations,
       count(a.interest_rate) AS known_rates,
       round(avg(a.interest_rate), 2) AS avg_rate
FROM hmda.application AS a
JOIN hmda.loan_type AS t ON t.loan_type_code = a.loan_type_code
JOIN hmda.loan_purpose AS p ON p.loan_purpose_code = a.loan_purpose_code
WHERE a.action_code = 1 AND a.loan_type_code = 4
GROUP BY a.state_code, t.description, p.description
ORDER BY originations DESC;

-- B5 = Q8: заявленный доход от 500 тысяч долларов.
EXPLAIN (ANALYZE, BUFFERS)
SELECT a.state_code, d.description AS decision,
       count(*) AS applications,
       count(x.income_thousands) AS known_income,
       round(avg(x.income_thousands), 2) AS avg_income_thousands
FROM hmda.application AS a
JOIN hmda.applicant_attributes AS x ON x.application_id = a.application_id
JOIN hmda.action_type AS d ON d.action_code = a.action_code
WHERE x.income_thousands >= 500
GROUP BY a.state_code, d.description
ORDER BY a.state_code, d.description;
