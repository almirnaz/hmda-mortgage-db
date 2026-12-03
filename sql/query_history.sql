-- Выполнять после настройки shared_preload_libraries и перезапуска PostgreSQL.
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;

-- Запросы с наибольшим общим временем работы в текущей базе.
SELECT calls, round(total_exec_time::numeric, 1) AS total_ms,
       round(mean_exec_time::numeric, 1) AS mean_ms,
       shared_blks_read, left(query, 120) AS query_text
FROM pg_stat_statements
WHERE dbid = (SELECT oid FROM pg_database WHERE datname = current_database())
ORDER BY total_exec_time DESC LIMIT 10;

-- Самые частые запросы. Счётчики накоплены с момента сброса статистики.
SELECT calls, round(total_exec_time::numeric, 1) AS total_ms,
       left(query, 120) AS query_text
FROM pg_stat_statements
WHERE dbid = (SELECT oid FROM pg_database WHERE datname = current_database())
ORDER BY calls DESC, total_exec_time DESC LIMIT 10;
