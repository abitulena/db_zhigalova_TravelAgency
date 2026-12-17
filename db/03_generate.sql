INSERT INTO clients (email, full_name)
SELECT 'client' || g || '@example.com', 'Клиент ' || g
FROM generate_series(1, 2000) g;

-- Клиенты 11..2010 (сгенерированные выше), туры 3..10: туры 1-2 и клиенты 1-10 остаются
-- под сценарии демо (race.sql, rls.sql, lab4.sql), чтобы случайные данные их не ломали.
-- random() стоит в самом SELECT, а не в подзапросе: подзапрос без связи с внешней строкой
-- вычисляется один раз, и все 2000 броней получили бы одного клиента и один тур.
INSERT INTO bookings (client_id, tour_id, seats, created_at)
SELECT
    11 + (random() * 1999)::int,
    3 + (random() * 7)::int,
    1 + (random() * 3)::int,
    now() - (random() * interval '365 days')
FROM generate_series(1, 2000);

-- Генерируем отзывы (для лабы 1, чтобы было 10+ строк)
INSERT INTO reviews (client_id, tour_id, rating, comment, created_at)
SELECT 
    c.id, 
    t.id, 
    (1 + (random() * 4)::int), -- рейтинг от 1 до 5
    'Отзыв на тур ' || t.title,
    now() - (random() * interval '365 days')
FROM clients c
CROSS JOIN (SELECT id, title FROM tours LIMIT 10) t
LIMIT 2000;