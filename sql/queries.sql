-- Q1. Пять заявок с наибольшим указанным доходом: сумма заявки и стоимость жилья.
-- Доход дан в тысячах долларов; одна заявка не равна одному уникальному человеку.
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

-- Q2. Заявки, где опубликованная стоимость жилья ниже 80% суммы заявки.
-- NULL не попадает в выборку; это не оценка фактического залога.
SELECT a.application_id, a.state_code, a.loan_amount, p.property_value,
       round(100 * p.property_value / a.loan_amount, 2) AS coverage_pct,
       count(*) OVER (PARTITION BY a.state_code) AS applications_in_state
FROM hmda.application AS a
JOIN hmda.property AS p ON p.application_id = a.application_id
WHERE p.property_value < 0.8 * a.loan_amount
ORDER BY a.state_code, a.application_id;

-- Q3. Решения одного кредитора; для примера берём первый LEI по алфавиту.
SELECT l.lei, count(*) AS applications,
       count(*) FILTER (WHERE a.action_code = 1) AS originated,
       count(*) FILTER (WHERE a.action_code = 3) AS denied
FROM hmda.application AS a
JOIN hmda.lender AS l ON l.lei = a.lei
WHERE l.lei = (SELECT min(lei) FROM hmda.lender)
GROUP BY l.lei
ORDER BY l.lei;

-- Q4. Отказы в Калифорнии по причине 1 (долг к доходу).
SELECT a.state_code, a.denial_reason_1, count(*) AS denials
FROM hmda.application AS a
WHERE a.state_code = 'CA' AND a.action_code = 3
  AND a.denial_reason_1 = '1'
GROUP BY a.state_code, a.denial_reason_1;

-- Q5. Ставка выданных кредитов USDA по целям. NULL не входит в среднее.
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

-- Q6. Место кредитора в каждом штате по числу выданных кредитов.
WITH lender_counts AS (
    SELECT state_code, lei, count(*) AS originated
    FROM hmda.application
    WHERE action_code = 1
    GROUP BY state_code, lei
), ranked AS (
    SELECT state_code, lei, originated,
           row_number() OVER (
               PARTITION BY state_code ORDER BY originated DESC, lei
           ) AS place
    FROM lender_counts
)
SELECT state_code, place, lei, originated
FROM ranked
WHERE place <= 5
ORDER BY state_code, place;

-- После загрузки или нового снимка витрину нужно обновить.
REFRESH MATERIALIZED VIEW hmda.mv_lender_outcomes;

-- Q7. Кредиторы с высокой долей отказов среди хотя бы 100 решений.
SELECT lei, state_code, applications, denied, denial_pct,
       known_income, avg_income_thousands, avg_property_value,
       avg_reported_ltv
FROM hmda.mv_lender_outcomes
WHERE applications >= 100
ORDER BY denial_pct DESC, applications DESC
LIMIT 10;

-- Q8. Высокий заявленный доход по решениям; единица — тысяча долларов.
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
