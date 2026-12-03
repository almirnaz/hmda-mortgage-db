-- Только справочники официальных кодов HMDA; заявок здесь нет.
INSERT INTO hmda.state (state_code) VALUES ('CA'), ('TX')
ON CONFLICT DO NOTHING;

INSERT INTO hmda.action_type (action_code, description) VALUES
    (1, 'Кредит выдан'),
    (2, 'Одобрено, но заявитель не принял'),
    (3, 'Отказано')
ON CONFLICT DO NOTHING;

INSERT INTO hmda.loan_type (loan_type_code, description) VALUES
    (1, 'Обычный'),
    (2, 'FHA'),
    (3, 'VA'),
    (4, 'USDA')
ON CONFLICT DO NOTHING;

INSERT INTO hmda.loan_purpose (loan_purpose_code, description) VALUES
    (1, 'Покупка жилья'),
    (2, 'Улучшение жилья'),
    (31, 'Рефинансирование'),
    (32, 'Рефинансирование с получением наличных'),
    (4, 'Другая цель'),
    (5, 'Не применимо')
ON CONFLICT DO NOTHING;
