# Карта данных

Источник — публичный CSV HMDA за 2024 год для CA и TX. В нём 99 полей; в базу загружены только поля, нужные для этой работы. Примеры показывают формат значения, а не одну конкретную заявку. `NULL` означает, что опубликованное числовое значение отсутствует либо записано как `NA` или `Exempt`.

| Источник данных | Сущность | Атрибут | Тип данных | Пример значения | Обязательность (Да/Нет) | Уникальность (Да/Нет) | Примечание (ПДн / коммерческая тайна / открытые) |
|---|---|---|---|---|---|---|---|
| Загрузчик | `source_batch` | `batch_id` | `bigint` | `1` | Да | Да | Служебный номер импорта |
| Параметр импорта | `source_batch` | `source_url` | `text` | URL FFIEC | Да | Нет | Открытые; пара с SHA-256 уникальна |
| SHA-256 файла | `source_batch` | `sha256` | `char(64)` | 64 шестнадцатеричных знака | Да | Нет | Служебная контрольная сумма |
| PostgreSQL | `source_batch` | `loaded_at` | `timestamptz` | `2026-12-02` | Да | Нет | Служебное время импорта |
| Загрузчик | `source_batch` | `row_count` | `bigint` | `1438117` | Да | Нет | Служебное число загруженных строк |
| CSV: `lei` | `lender` | `lei` | `text` | код из 20 знаков | Да | Да | Открытые; код организации, не человека |
| CSV: `state_code` | `state` | `state_code` | `char(2)` | `TX` | Да | Да | Открытые |
| CSV: `state_code` | `county` | `state_code` | `char(2)` | `TX` | Да | Нет | Открытые; часть составного PK |
| CSV: `county_code` | `county` | `county_code` | `char(5)` | `48201` | Да | Нет | Открытые; часть составного PK |
| CSV: `action_taken` | `action_type` | `action_code` | `smallint` | `1` | Да | Да | Открытые |
| Словарь HMDA | `action_type` | `description` | `text` | Кредит выдан | Да | Нет | Открытые |
| CSV: `loan_type` | `loan_type` | `loan_type_code` | `smallint` | `1` | Да | Да | Открытые |
| Словарь HMDA | `loan_type` | `description` | `text` | Обычный | Да | Нет | Открытые |
| CSV: `loan_purpose` | `loan_purpose` | `loan_purpose_code` | `smallint` | `1` | Да | Да | Открытые |
| Словарь HMDA | `loan_purpose` | `description` | `text` | Покупка жилья | Да | Нет | Открытые |
| Загрузчик | `application` | `application_id` | `bigint` | `1001` | Да | Да | Служебный ID записи, не человека |
| `source_batch.batch_id` | `application` | `batch_id` | `bigint` | `1` | Да | Нет | Служебный FK; пара с `source_row` уникальна |
| Позиция строки CSV | `application` | `source_row` | `bigint` | `1001` | Да | Нет | Служебный номер; пара с `batch_id` уникальна |
| CSV: `lei` | `application` | `lei` | `text` | код из 20 знаков | Да | Нет | Открытые; FK кредитора |
| CSV: `state_code` | `application` | `state_code` | `char(2)` | `TX` | Да | Нет | Открытые; FK штата |
| CSV: `county_code` | `application` | `county_code` | `char(5)` | `48201` | Нет | Нет | Открытые; вместе со штатом FK округа |
| CSV: `action_taken` | `application` | `action_code` | `smallint` | `3` | Да | Нет | Открытые; FK результата |
| CSV: `loan_type` | `application` | `loan_type_code` | `smallint` | `1` | Нет | Нет | Открытые; FK вида кредита |
| CSV: `loan_purpose` | `application` | `loan_purpose_code` | `smallint` | `1` | Нет | Нет | Открытые; FK цели |
| CSV: `loan_amount` | `application` | `loan_amount` | `numeric(16,2)` | `350000.00` | Да | Нет | Открытые; доллары, доступ к строкам ограничен |
| CSV: `interest_rate` | `application` | `interest_rate` | `numeric(12,4)` | `6.2500` | Нет | Нет | Открытые; проценты |
| CSV: `denial_reason-1` | `application` | `denial_reason_1` | `text` | `1` | Нет | Нет | Открытые; первая причина отказа |
| `application.application_id` | `property` | `application_id` | `bigint` | `1001` | Да | Да | Служебный PK и FK |
| CSV: `property_value` | `property` | `property_value` | `numeric(16,2)` | `450000.00` | Нет | Нет | Открытые; доллары, значение округлено источником |
| CSV: `loan_to_value_ratio` | `property` | `reported_ltv` | `numeric` | `78.5` | Нет | Нет | Открытые; процент LTV |
| CSV: `occupancy_type` | `property` | `occupancy_type` | `smallint` | `1` | Нет | Нет | Открытые |
| CSV: `lien_status` | `property` | `lien_status` | `smallint` | `1` | Нет | Нет | Открытые |
| `application.application_id` | `applicant_attributes` | `application_id` | `bigint` | `1001` | Да | Да | Служебный PK и FK |
| CSV: `income` | `applicant_attributes` | `income_thousands` | `numeric(16,2)` | `95` | Нет | Нет | Открытые; годовой доход в тысячах долларов, доступ ограничен |
| CSV: `debt_to_income_ratio` | `applicant_attributes` | `dti_band` | `text` | `30%-<36%` | Нет | Нет | Открытые; число или диапазон, доступ ограничен |
| PostgreSQL | `audit_log` | `audit_id` | `bigint` | `1` | Да | Да | Служебный номер события |
| PostgreSQL | `audit_log` | `event_at` | `timestamptz` | `2026-12-02 12:00+03` | Да | Нет | Служебное время события |
| `session_user` | `audit_log` | `actor` | `text` | `db_user` | Да | Нет | Логин может быть ПДн сотрудника |
| Триггер | `audit_log` | `table_name` | `text` | `hmda.application` | Да | Нет | Служебное имя таблицы |
| Триггер | `audit_log` | `operation` | `text` | `UPDATE` | Да | Нет | Служебная операция |
| Триггер | `audit_log` | `old_row` | `jsonb` | JSON до изменения | Нет | Нет | Копия полей записи, доступ только администратору |
| Триггер | `audit_log` | `new_row` | `jsonb` | JSON после изменения | Нет | Нет | Копия полей записи, доступ только администратору |

Публичный HMDA не содержит имени и постоянного идентификатора заявителя. Опубликованные финансовые поля не объявляются здесь коммерческой тайной; прямые идентификаторы заявителя в базу не загружаются. Возраст, пол и раса из CSV сознательно не импортируются. Сочетание географии и финансовых признаков всё же может повышать риск косвенной идентификации. Служебный логин в журнале может идентифицировать сотрудника, поэтому журнал закрыт от обычных ролей. В учебной базе доступ к отдельным финансовым строкам дополнительно ограничен независимо от публичности исходного CSV.
