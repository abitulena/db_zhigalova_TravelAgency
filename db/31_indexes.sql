-- Лаба 5. Индексы под медленные запросы и на внешние ключи.
-- Индексы создаются после загрузки данных (30_bigdata.sql): так строить индекс быстрее,
-- чем обновлять его при каждой из 200 000 вставок.

-- Запрос 1: отзывы тура (reviews WHERE tour_id = ...). Он же индекс на внешний ключ reviews.tour_id.
-- INCLUDE (rating): оценка лежит в самом индексе, поэтому avg(rating) по туру читается
-- без обращения к таблице (Index Only Scan, ★).
CREATE INDEX reviews_tour_idx ON reviews (tour_id) INCLUDE (rating);

-- Запрос 2: брони тура за период (bookings WHERE tour_id = ... AND created_at BETWEEN ...).
-- Составной: сначала колонка с равенством, потом колонка диапазона. Он же индекс на внешний
-- ключ bookings.tour_id, потому что начинается с tour_id.
CREATE INDEX bookings_tour_created_idx ON bookings (tour_id, created_at);

-- Запрос 3: поиск клиента по email без учёта регистра (WHERE lower(email) = ...).
-- Функциональный индекс (★): обычный индекс по email здесь не поможет.
CREATE INDEX clients_email_lower_idx ON clients (lower(email));

-- ★★ (а) Полнотекстовый поиск по тексту отзыва
CREATE INDEX reviews_comment_fts_idx ON reviews USING gin (to_tsvector('russian', comment));

-- Остальные внешние ключи.
-- bookings.client_id не нужен: его покрывает UNIQUE (client_id, tour_id, created_at).
-- hotels.country_id покрывает UNIQUE (country_id, name), tour_tag_links.tour_id покрывает PRIMARY KEY.
CREATE INDEX reviews_client_idx      ON reviews (client_id);
CREATE INDEX tours_hotel_idx         ON tours (hotel_id);
CREATE INDEX tour_tag_links_tag_idx  ON tour_tag_links (tag_id);

-- Статистика по новым индексам (для выражения lower(email) она собирается только после создания индекса)
VACUUM ANALYZE reviews;
VACUUM ANALYZE bookings;
VACUUM ANALYZE clients;
VACUUM ANALYZE tours;