-- ============================================================
-- Лаба 5. Производительность
-- Главная таблица: bookings (202 010 строк)
-- ============================================================

-- ============================================================
-- Пункт 5. Индекс есть, но база его не использует (Seq Scan)
-- Индексы НЕ удаляются. Эти шаги идут первыми, чтобы dbcheck
-- точно видел: перед ними не было DROP INDEX.
-- ============================================================

-- Индекс clients_email_lower_idx (lower(email)) не подходит для upper(email)
-- expect: plan seq
EXPLAIN ANALYZE
SELECT * FROM clients WHERE upper(email) = 'CLIENT1@EXAMPLE.COM';

-- Индекс bookings_tour_created_idx не помогает: условие подходит 97% строк
-- expect: plan seq
EXPLAIN ANALYZE
SELECT * FROM bookings WHERE tour_id > 100;

-- ============================================================
-- 1. До индекса: отзывы тура (Seq Scan)
-- ============================================================
-- expect: plan seq
BEGIN;
DROP INDEX IF EXISTS reviews_tour_idx;
EXPLAIN ANALYZE
SELECT * FROM reviews WHERE tour_id = 2500;
ROLLBACK;

-- ============================================================
-- 1. После индекса: обычный Index Scan по reviews_tour_idx
-- ============================================================
-- expect: plan index
EXPLAIN ANALYZE
SELECT * FROM reviews WHERE tour_id = 2500;

-- ============================================================
-- 1. После индекса: покрывающий Index Only Scan (avg(rating))
-- ============================================================
-- expect: plan only
EXPLAIN ANALYZE
SELECT avg(rating) FROM reviews WHERE tour_id = 2500;

-- ============================================================
-- 2. До индекса: брони тура за период с сортировкой
-- ============================================================
-- expect: plan seq
BEGIN;
DROP INDEX IF EXISTS bookings_tour_created_idx;
EXPLAIN ANALYZE
SELECT * FROM bookings
WHERE tour_id = 2500
  AND created_at >= '2026-01-01' AND created_at < '2026-03-01'
ORDER BY created_at;
ROLLBACK;

-- ============================================================
-- 2. После составного индекса bookings_tour_created_idx (tour_id, created_at)
-- ============================================================
-- expect: plan index
EXPLAIN ANALYZE
SELECT * FROM bookings
WHERE tour_id = 2500
  AND created_at >= '2026-01-01' AND created_at < '2026-03-01'
ORDER BY created_at;

-- ============================================================
-- 3. До индекса: клиент по email без учёта регистра
-- ============================================================
-- expect: plan seq
BEGIN;
DROP INDEX IF EXISTS clients_email_lower_idx;
EXPLAIN ANALYZE
SELECT * FROM clients WHERE lower(email) = 'client1@example.com';
ROLLBACK;

-- ============================================================
-- 3. После функционального индекса clients_email_lower_idx (lower(email))
-- ============================================================
-- expect: plan clients_email_lower_idx
EXPLAIN ANALYZE
SELECT * FROM clients WHERE lower(email) = 'client1@example.com';

-- ============================================================
-- 4. До индекса: полнотекстовый поиск по комментариям (Seq Scan)
-- ============================================================
-- expect: plan seq
BEGIN;
DROP INDEX IF EXISTS reviews_comment_fts_idx;
EXPLAIN ANALYZE
SELECT * FROM reviews
WHERE to_tsvector('russian', comment) @@ to_tsquery('russian', 'багаж');
ROLLBACK;

-- ============================================================
-- 4. После GIN-индекса reviews_comment_fts_idx: поиск через @@
-- ============================================================
-- expect: plan reviews_comment_fts_idx
EXPLAIN ANALYZE
SELECT * FROM reviews
WHERE to_tsvector('russian', comment) @@ to_tsquery('russian', 'багаж');

-- Сравнение: LIKE по середине строки — GIN не помогает
-- expect: plan seq
EXPLAIN ANALYZE
SELECT * FROM reviews WHERE comment ILIKE '%багаж%';

-- ============================================================
-- Размеры таблиц и индексов
-- ============================================================
SELECT
    relname AS table,
    pg_size_pretty(pg_relation_size(oid)) AS table_size,
    pg_size_pretty(pg_indexes_size(oid))  AS indexes_size
FROM pg_class
WHERE relname IN ('bookings', 'reviews', 'clients')
ORDER BY relname;

-- ============================================================
-- ★★ (б) Секционирование по дате
-- ============================================================

-- План по секционированной таблице: читается только нужная секция
-- expect: plan index
EXPLAIN ANALYZE
SELECT * FROM tickets_part
WHERE sold_at >= '2026-10-01' AND sold_at < '2026-11-01'
  AND session_no = 42;

-- Сравнение: без диапазона по дате — читаются все секции
-- expect: plan seq
EXPLAIN ANALYZE
SELECT * FROM tickets_part
WHERE session_no = 42;

-- Размеры секций
SELECT
    c.relname AS partition,
    pg_size_pretty(pg_relation_size(c.oid)) AS size
FROM pg_class c
JOIN pg_inherits i ON i.inhrelid = c.oid
JOIN pg_class p ON p.oid = i.inhparent
WHERE p.relname = 'tickets_part'
ORDER BY c.relname;