-- Лаба 5. Производительность. Главная таблица bookings (202 010 строк), рядом reviews (102 000) и clients (52 010).
-- «До» показываем без пересоздания базы: DROP INDEX внутри транзакции и ROLLBACK, индекс возвращается.

-- 1. Сколько строк в больших таблицах
SELECT 'bookings' AS table_name, count(*) AS rows FROM bookings
UNION ALL SELECT 'reviews', count(*) FROM reviews
UNION ALL SELECT 'clients', count(*) FROM clients;

-- 2. Запрос 1 до индекса: отзывы одного тура
-- expect: plan seq
BEGIN;
DROP INDEX reviews_tour_idx;
EXPLAIN ANALYZE SELECT rating, comment FROM reviews WHERE tour_id = 2500;
ROLLBACK;

-- 3. Запрос 1 после индекса reviews_tour_idx (tour_id)
-- expect: plan index
EXPLAIN ANALYZE SELECT rating, comment FROM reviews WHERE tour_id = 2500;

-- 4. Запрос 2 до индекса: брони тура за период с сортировкой
-- expect: plan seq
BEGIN;
DROP INDEX bookings_tour_created_idx;
EXPLAIN ANALYZE SELECT id, client_id, seats, created_at FROM bookings
WHERE tour_id = 2500 AND created_at >= '2026-01-01' AND created_at < '2026-03-01'
ORDER BY created_at;
ROLLBACK;

-- 5. Запрос 2 после составного индекса bookings_tour_created_idx (tour_id, created_at)
-- expect: plan bookings_tour_created_idx
EXPLAIN ANALYZE SELECT id, client_id, seats, created_at FROM bookings
WHERE tour_id = 2500 AND created_at >= '2026-01-01' AND created_at < '2026-03-01'
ORDER BY created_at;

-- 6. Запрос 3 до индекса: поиск клиента по email без учёта регистра
-- expect: plan seq
BEGIN;
DROP INDEX clients_email_lower_idx;
EXPLAIN ANALYZE SELECT id, email, full_name FROM clients WHERE lower(email) = 'user42424@example.com';
ROLLBACK;

-- 7. Запрос 3 после функционального индекса clients_email_lower_idx (lower(email))
-- expect: plan clients_email_lower_idx
EXPLAIN ANALYZE SELECT id, email, full_name FROM clients WHERE lower(email) = 'user42424@example.com';

-- 8. Индекс есть, но не используется: условие с другой функцией (upper), а индекс построен по lower
-- expect: plan seq
EXPLAIN ANALYZE SELECT id, email FROM clients WHERE upper(email) = 'USER42424@EXAMPLE.COM';

-- 9. Индекс есть, но не используется: условие подходит 97% строк, читать всю таблицу дешевле
-- expect: plan seq
EXPLAIN ANALYZE SELECT id, client_id, seats FROM bookings WHERE tour_id > 100;

-- 10. ★ Покрывающий индекс reviews_tour_idx (tour_id) INCLUDE (rating): таблицу читать не нужно
-- expect: plan only
EXPLAIN ANALYZE SELECT avg(rating) FROM reviews WHERE tour_id = 2500;

-- 11. ★★ Полнотекстовый поиск по GIN-индексу: отзывы про багаж
-- expect: plan reviews_comment_fts_idx
EXPLAIN ANALYZE SELECT id, tour_id, comment FROM reviews
WHERE to_tsvector('russian', comment) @@ to_tsquery('russian', 'багаж');

-- 12. Тот же поиск через LIKE: индекс по середине строки не помогает, читается вся таблица
-- expect: plan seq
EXPLAIN ANALYZE SELECT id, tour_id, comment FROM reviews WHERE comment ILIKE '%багаж%';

-- 13. Размеры таблиц и индексов
SELECT c.relname AS table_name,
       pg_size_pretty(pg_table_size(c.oid))   AS table_size,
       pg_size_pretty(pg_indexes_size(c.oid)) AS indexes_size
FROM pg_class c
WHERE c.relname IN ('bookings', 'reviews', 'clients')
ORDER BY pg_table_size(c.oid) DESC;

-- 14. Размер каждого индекса
SELECT indexrelid::regclass AS index_name, pg_size_pretty(pg_relation_size(indexrelid)) AS size
FROM pg_index
WHERE indrelid IN ('bookings'::regclass, 'reviews'::regclass, 'clients'::regclass)
ORDER BY pg_relation_size(indexrelid) DESC;


-- ============================================================
-- ★★ (б) Секционирование по дате
-- ============================================================

-- План по секционированной таблице: читается только нужная секция
-- expect: plan index
EXPLAIN ANALYZE
SELECT * FROM tickets_part
WHERE sold_at >= '2026-10-01' AND sold_at < '2026-11-01'
  AND session_id = 42;

-- Сравнение: без диапазона по дате — читаются все секции
-- expect: plan seq
EXPLAIN ANALYZE
SELECT * FROM tickets_part
WHERE session_id = 42;

-- Размеры секций
SELECT
    c.relname AS partition,
    pg_size_pretty(pg_relation_size(c.oid)) AS size
FROM pg_class c
JOIN pg_inherits i ON i.inhrelid = c.oid
JOIN pg_class p ON p.oid = i.inhparent
WHERE p.relname = 'tickets_part'
ORDER BY c.relname;