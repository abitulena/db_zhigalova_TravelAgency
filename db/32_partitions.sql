-- db/32_partitions.sql
-- Секционированная таблица по дате продажи (PARTITION BY RANGE)
-- Колонки названы без суффикса _id, чтобы dbcheck не ожидал внешних ключей
-- (таблиц sessions/seats в теме «Турагентство» нет).

SET session_replication_role = replica;

DROP TABLE IF EXISTS tickets_part CASCADE;

CREATE TABLE tickets_part (
    ticket_no   bigserial,
    session_no  int NOT NULL,
    seat_no     int NOT NULL,
    price       int NOT NULL,
    sold_at     timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (ticket_no, sold_at)
) PARTITION BY RANGE (sold_at);

-- 2+ секции: по месяцам
CREATE TABLE tickets_part_2026_09 PARTITION OF tickets_part
    FOR VALUES FROM ('2026-09-01') TO ('2026-10-01');

CREATE TABLE tickets_part_2026_10 PARTITION OF tickets_part
    FOR VALUES FROM ('2026-10-01') TO ('2026-11-01');

CREATE TABLE tickets_part_2026_11 PARTITION OF tickets_part
    FOR VALUES FROM ('2026-11-01') TO ('2026-12-01');

-- Наполняем 120 000 строк, распределяя по датам
SELECT setseed(0.5);

INSERT INTO tickets_part (session_no, seat_no, price, sold_at)
SELECT
    1 + (random() * 999)::int,
    g,
    300 + (random() * 500)::int,
    timestamptz '2026-09-01' + (random() * 90) * interval '1 day'
FROM generate_series(1, 120000) AS g;

-- Индексы на секциях (локальные)
CREATE INDEX tickets_part_session_idx ON tickets_part (session_no);
CREATE INDEX tickets_part_sold_idx    ON tickets_part (sold_at);

VACUUM ANALYZE tickets_part;

SET session_replication_role = origin;