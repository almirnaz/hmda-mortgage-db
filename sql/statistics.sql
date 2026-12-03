-- Размеры таблиц и их индексов: pg_total_relation_size включает всё.
SELECT relname AS table_name, n_live_tup AS estimated_rows,
       pg_size_pretty(pg_relation_size(relid)) AS table_size,
       pg_size_pretty(pg_indexes_size(relid)) AS index_size,
       pg_size_pretty(pg_total_relation_size(relid)) AS total_size
FROM pg_stat_user_tables
WHERE schemaname = 'hmda'
ORDER BY pg_total_relation_size(relid) DESC;

-- Частота последовательных и индексных сканирований таблиц.
SELECT relname AS table_name, seq_scan, seq_tup_read,
       idx_scan, idx_tup_fetch, n_tup_ins, n_tup_upd, n_tup_del
FROM pg_stat_user_tables
WHERE schemaname = 'hmda'
ORDER BY seq_tup_read DESC;

-- Использование каждого индекса и его размер.
SELECT relname AS table_name, indexrelname AS index_name,
       idx_scan, idx_tup_read, idx_tup_fetch,
       pg_size_pretty(pg_relation_size(indexrelid)) AS index_size
FROM pg_stat_user_indexes
WHERE schemaname = 'hmda'
ORDER BY idx_scan DESC, indexrelname;

-- Чтения с диска и попадания в shared_buffers по таблицам.
SELECT relname AS table_name, heap_blks_read, heap_blks_hit,
       idx_blks_read, idx_blks_hit
FROM pg_statio_user_tables
WHERE schemaname = 'hmda'
ORDER BY heap_blks_read DESC;

-- Текущие выполняющиеся запросы (только снимок, не история).
SELECT pid, now() - query_start AS duration, wait_event_type,
       left(query, 120) AS query_text
FROM pg_stat_activity
WHERE datname = current_database() AND state = 'active'
ORDER BY duration DESC;

-- Для истории частых и затратных запросов нужен pg_stat_statements.
-- В postgresql.conf: shared_preload_libraries = 'pg_stat_statements'
-- После перезапуска: CREATE EXTENSION pg_stat_statements;
-- Затем можно выполнить отдельно:
-- SELECT calls, round(total_exec_time::numeric, 1) AS total_ms,
--        round(mean_exec_time::numeric, 1) AS mean_ms,
--        left(query, 120) AS query_text
-- FROM pg_stat_statements
-- ORDER BY total_exec_time DESC LIMIT 10;
