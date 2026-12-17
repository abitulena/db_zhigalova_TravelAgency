-- Лаба 5. Большой объём данных.
-- Главная таблица для лабы 5: bookings, около 202 000 строк (2 000 из 03_generate.sql + 200 000 отсюда).
-- Для разговора об индексах так же растут reviews (около 102 000 строк) и clients (около 52 000).
-- Скрипт выполняется сам при первом docker compose up, после 12_triggers.sql.

-- Одинаковые «случайные» данные при каждом пересоздании базы
SELECT setseed(0.5);

-- Триггеры лабы 3 (аудит туров, updated_at) замедляют массовую вставку и забивают журнал.
-- На время загрузки отключаем их (нужен суперпользователь, при инициализации он и есть).
-- Проверки внешних ключей тоже отключены: идентификаторы ниже берутся из существующих строк.
SET session_replication_role = replica;

-- Отели: 10 из seed + 90 новых = 100
INSERT INTO hotels (country_id, name, stars)
SELECT 1 + floor(random() * (SELECT max(id) FROM countries))::int,
       'Отель №' || g,
       1 + floor(random() * 5)::int
FROM generate_series(1, 90) AS g;

-- Туры: 10 из seed + 5 000 новых. Все заканчиваются до 2026-07-01, то есть уже прошли.
INSERT INTO tours (hotel_id, title, starts_at, ends_at, price)
SELECT hotel_id,
       'Тур №' || n,
       starts,
       starts + days * interval '1 day',
       price
FROM (
    SELECT g AS n,
           1 + floor(random() * (SELECT max(id) FROM hotels))::int                 AS hotel_id,
           timestamptz '2025-01-01 00:00+03' + floor(random() * 515) * interval '1 day' AS starts,
           3 + floor(random() * 12)::int                                           AS days,
           round((20000 + random() * 180000)::numeric, -2)                         AS price
    FROM generate_series(1, 5000) AS g
) s;

-- Клиенты: 2 010 + 50 000 новых. Email в смешанном регистре: под него нужен lower(email)
INSERT INTO clients (email, full_name)
SELECT 'User' || g || '@Example.com', 'Клиент ' || g
FROM generate_series(1, 50000) AS g;

-- Брони: 200 000 новых на новые туры (id от 11), клиенты от 11. Бронь делается за 1-120 дней до начала тура
INSERT INTO bookings (client_id, tour_id, seats, created_at)
SELECT 11 + floor(random() * ((SELECT max(id) FROM clients) - 10))::int AS client_id,
       t.id,
       1 + floor(random() * 4)::int,
       t.starts_at - random() * interval '120 days'
FROM (SELECT 11 + floor(random() * ((SELECT max(id) FROM tours) - 10))::int AS tour_id
      FROM generate_series(1, 200000)) g
JOIN tours t ON t.id = g.tour_id;

-- Отзывы: 100 000 новых, через 0-30 дней после конца тура. Оценки перекошены в сторону 5,
-- в 0,5% отзывов упомянут потерянный багаж (редкое слово для полнотекстового поиска)
INSERT INTO reviews (client_id, tour_id, rating, comment, created_at)
SELECT g.client_id,
       t.id,
       g.rating,
       (ARRAY['Ужасный тур', 'Плохой тур', 'Обычный тур', 'Хороший тур', 'Отличный тур'])[g.rating]
           || ': ' || (ARRAY['чистый пляж', 'вкусная кухня', 'уставший гид', 'шумный отель',
                             'интересные экскурсии', 'долгий перелёт', 'холодная вода в бассейне',
                             'вежливый персонал', 'тесный номер', 'красивый вид из окна',
                             'удобный трансфер', 'скудный завтрак'])[1 + floor(random() * 12)::int]
           || ' и ' || (ARRAY['чистый пляж', 'вкусная кухня', 'уставший гид', 'шумный отель',
                              'интересные экскурсии', 'долгий перелёт', 'холодная вода в бассейне',
                              'вежливый персонал', 'тесный номер', 'красивый вид из окна',
                              'удобный трансфер', 'скудный завтрак'])[1 + floor(random() * 12)::int]
           || '.' || CASE WHEN g.r2 < 0.005 THEN ' Потеряли багаж в аэропорту.' ELSE '' END,
       t.ends_at + random() * interval '30 days'
FROM (
    SELECT 11 + floor(random() * ((SELECT max(id) FROM clients) - 10))::int AS client_id,
           11 + floor(random() * ((SELECT max(id) FROM tours) - 10))::int   AS tour_id,
           CASE WHEN r < 0.05 THEN 1 WHEN r < 0.10 THEN 2 WHEN r < 0.20 THEN 3
                WHEN r < 0.50 THEN 4 ELSE 5 END                              AS rating,
           random()                                                          AS r2
    FROM (SELECT random() AS r FROM generate_series(1, 100000)) x
) g
JOIN tours t ON t.id = g.tour_id;

RESET session_replication_role;

-- Материализованное представление из лабы 3 строилось на малых данных: пересчитываем
REFRESH MATERIALIZED VIEW mv_revenue_monthly;

-- Свежая статистика для планировщика и карта видимости для Index Only Scan
VACUUM ANALYZE hotels;
VACUUM ANALYZE tours;
VACUUM ANALYZE clients;
VACUUM ANALYZE bookings;
VACUUM ANALYZE reviews;