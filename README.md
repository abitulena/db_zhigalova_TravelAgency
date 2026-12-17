# Турагентство

Тема № __: **Турагентство**. База хранит данные о странах, отелях, турах,
клиентах и их бронированиях; нужна турагентам для учёта продаж.

| | |
| --- | --- |
| Главная таблица | `tours` — туры (отель, даты, цена) |
| Связь N:M | `tours` и `tour_tags` через `tour_tag_links` |
| Бизнес-правило | Цена тура больше нуля, дата окончания позже даты начала |
| СУБД | PostgreSQL 17 в Docker |

## Задания курса

Правила курса, установка и порядок сдачи: [docs/README.md](docs/README.md).

| Лаба | Задание |
| --- | --- |
| 1. Модель данных и схема | [docs/lab-1.md](docs/lab-1.md) |
| 2. Запросы | [docs/lab-2.md](docs/lab-2.md) |
| 3. Логика в базе | [docs/lab-3.md](docs/lab-3.md) |
| 4. Транзакции и доступ | [docs/lab-4.md](docs/lab-4.md) |
| 5. Производительность | [docs/lab-5.md](docs/lab-5.md) |
| Витрина к защите | [docs/showcase.md](docs/showcase.md) |

## Как запустить

```bash
cp .env.example .env          # пароли и порт
docker compose up -d          # при первом запуске выполняются скрипты из db/
dbcheck run demo/lab1.sql     # сценарий лабы 1
```

Работа с базой: `docker compose exec db psql -U postgres -d app`. Сценарии выполняются в `psql` командой `\i /demo/lab1.sql`.

После изменения скриптов в `db/` базу нужно пересоздать: `docker compose down -v && docker compose up -d`.

## ER-диаграмма

```mermaid
erDiagram
    COUNTRIES ||--o{ HOTELS         : "has"
    HOTELS    ||--o{ TOURS          : "offers"
    CLIENTS   ||--o{ BOOKINGS       : "makes"
    CLIENTS   ||--o{ REVIEWS        : "writes"
    TOURS     ||--o{ BOOKINGS       : "booked in"
    TOURS     ||--o{ REVIEWS        : "has"
    TOURS     ||--o{ TOUR_TAG_LINKS : "tagged"
    TOUR_TAGS ||--o{ TOUR_TAG_LINKS : "used in"

    countries {
        int id PK
        text name
    }
    hotels {
        int id PK
        int country_id FK
        text name
        int stars
    }
    tours {
        int id PK
        int hotel_id FK
        text title
        timestamptz starts_at
        timestamptz ends_at
        numeric price
        timestamptz updated_at
    }
    clients {
        int id PK
        text email
        text full_name
    }
    bookings {
        int id PK
        int client_id FK
        int tour_id FK
        int seats
        timestamptz created_at
    }
    reviews {
        int id PK
        int client_id FK
        int tour_id FK
        int rating
        text comment
        timestamptz created_at
    }
    tour_tags {
        int id PK
        text name
    }
    tour_tag_links {
        int tour_id PK, FK
        int tag_id PK, FK
    }
    tickets_part {
        bigint ticket_id PK
        int session_id
        int seat_id
        int price
        timestamptz sold_at
    }
```

Связующая таблица — `tour_tag_links`: два внешних ключа (`tour_id`, `tag_id`)
на разные таблицы, покрытые составным PRIMARY KEY. Реализует связь N:M
между турами и тегами.

## Ограничения

| Ограничение | Таблица и колонки | Зачем |
| --- | --- | --- |
| `UNIQUE` | `clients.email` | Email клиента уникален |
| `UNIQUE` | `countries.name` | Название страны уникально |
| `UNIQUE` | `tour_tags.name` | Название тега уникально |
| `UNIQUE` | `hotels (country_id, name)` | В одной стране нет двух отелей с одним именем |
| `UNIQUE` | `bookings (client_id, tour_id, created_at)` | Один клиент не бронирует один тур дважды в одну секунду |
| `CHECK` | `hotels.stars` | Звёздность отеля от 1 до 5 |
| `CHECK` | `tours.price` | Цена тура больше нуля |
| `CHECK` | `tours (ends_at > starts_at)` | Тур не может кончаться раньше начала |
| `CHECK` | `bookings.seats` | Мест в брони больше нуля |
| `NOT NULL` | Все обязательные поля (см. `db/01_schema.sql`) | Пустые значения запрещены |

## Нормализация

### Плоская таблица (как было бы без нормализации)

| booking_id | client_name | client_email | hotel | country | price | tags |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Иванов Иван | ivanov@mail.ru | Sun Beach | Турция | 85000 | пляж, all inclusive |
| 2 | Иванов Иван | ivanov@mail.ru | Sun Beach | Турция | 85000 | пляж, all inclusive |
| 3 | Петрова Анна | petrova@mail.ru | Blue Bay | Турция | 45000 | пляж |

Проблемы:

- Имя и email клиента повторяются в каждой его брони. При смене email придётся править много строк.
- Название отеля и страна дублируются.
- Список через запятую в `tags` — нарушение 1НФ (в ячейке не одно значение).

### Разбито до 3НФ

- **1НФ:** теги вынесены в `tour_tags` и связующую `tour_tag_links`.
- **2НФ:** клиент → `clients`, отель → `hotels`, тур → `tours`. Каждый неключевой столбец зависит от PK своей таблицы.
- **3НФ:** страна → `countries`. В `hotels` остался только `country_id`.

### Типы данных

| Данные | Тип | Почему |
| --- | --- | --- |
| Деньги (`price`) | `numeric(10,2)` | `float` хранит приближённо: 0.1 + 0.2 ≠ 0.3 |
| Даты и время | `timestamptz` | Учитывает часовой пояс |
| Страна отеля | FK на `countries` | Справочник, а не строка в каждой строке |

## Что происходит при удалении (ON DELETE)

| Связь | ON DELETE | Причина |
| --- | --- | --- |
| `hotels.country_id → countries.id` | `RESTRICT` | Страну с отелями удалять нельзя |
| `tours.hotel_id → hotels.id` | `RESTRICT` | Тур без отеля бессмысленен |
| `bookings.client_id → clients.id` | `CASCADE` | Удалили клиента — чистим его брони |
| `bookings.tour_id → tours.id` | `RESTRICT` | Тур с бронями удалять нельзя |
| `tour_tag_links.tour_id → tours.id` | `CASCADE` | Связь без тура бессмысленна |
| `tour_tag_links.tag_id → tour_tags.id` | `CASCADE` | Связь без тега бессмысленна |


## Гонка

В `demo/race.sql` два окна одновременно бронируют последнее место на туре
(лимит — 10 мест, задан в функции `free_seats`).

**Шаги гонки:**
1. `[setup]` занимает 9 мест на туре 2, остаётся 1 свободное.
2. Окно A вызывает `book_tour(2, 2, 1)`: функция `free_seats` видит 1 свободное
   место, вставляет бронь, но **не фиксирует** транзакцию.
3. Окно B вызывает `book_tour(3, 2, 1)`: изоляция `READ COMMITTED` (по умолчанию)
   не показывает незафиксированную строку A, поэтому `free_seats` снова видит
   1 свободное место и тоже вставляет бронь.
4. Оба окна делают `COMMIT`. Сумма мест = 11 > 10, правило нарушено.
   `[check]` возвращает `false`.

**Почему триггер из лабы 3 не спасает:** триггер срабатывает на `INSERT` и не
видит незафиксированную строку другой сессии — проверка «сумма мест ≤ 10»
всё равно прошла бы дважды.

**Исправление (`demo/race_fixed.sql`):** функция `book_tour_safe`
(`SECURITY DEFINER`, `search_path = public, pg_temp`) делает
`SELECT ... FROM tours WHERE id = p_tour_id FOR UPDATE`. Это блокирует строку
тура до конца транзакции. Окно B ждёт, пока A не закоммитит. После коммита A
функция B пересчитывает занятые места, видит, что свободных нет, и выбрасывает
исключение. `[check]` возвращает `true`.

## Производительность

**Данные.** `db/30_bigdata.sql` наполняет базу через `generate_series` и `setseed(0.5)`
(при каждом пересоздании данные одинаковые). Главная таблица лабы 5 — `bookings`
(`main_table = "bookings"` в `dbcheck.toml`).

| Таблица | Строк |
| --- | --- |
| `bookings` | 202 010 |
| `reviews` | 102 000 |
| `clients` | 52 010 |
| `tours` | 5 010 |
| `hotels` | 100 |

На время загрузки отключены триггеры лабы 3 (`SET session_replication_role = replica`),
иначе каждая из тысяч новых строк `tours` писалась бы в журнал изменений. После загрузки
пересчитано материализованное представление и выполнен `VACUUM ANALYZE`. Индексы лежат в
`db/31_indexes.sql`, сценарий с планами в `demo/lab5.sql`. «До» показано без пересоздания базы:
`DROP INDEX` внутри транзакции и `ROLLBACK`.

### До / после

| № | Запрос | Индекс | До | После | Быстрее |
| --- | --- | --- | --- | --- | --- |
| 1 | Отзывы тура: `reviews WHERE tour_id = 2500` | `reviews_tour_idx (tour_id) INCLUDE (rating)` | Seq Scan, 5,9 мс | Bitmap Index Scan, 0,06 мс | в 90 раз |
| 2 | Брони тура за период с сортировкой: `bookings WHERE tour_id = 2500 AND created_at >= '2026-01-01' AND created_at < '2026-03-01' ORDER BY created_at` | составной `bookings_tour_created_idx (tour_id, created_at)` | Parallel Seq Scan, 12,3 мс | Bitmap Index Scan, 0,08 мс | в 150 раз |
| 3 | Клиент по email без учёта регистра: `clients WHERE lower(email) = '...'` | функциональный `clients_email_lower_idx (lower(email))` | Seq Scan, 10,4 мс | Index Scan, 0,018 мс | в 580 раз |
| ★★ | Отзывы про багаж: `to_tsvector('russian', comment) @@ to_tsquery('russian', 'багаж')` против `comment ILIKE '%багаж%'` | GIN `reviews_comment_fts_idx` | `ILIKE`: Seq Scan, 82 мс | `@@`: Bitmap Index Scan, 0,55 мс | в 150 раз |

Время — `Execution Time` из `EXPLAIN ANALYZE`, прогон на уже прогретой базе.

**Почему стало быстрее.** Без индекса база читает все страницы таблицы подряд (Seq Scan) и
проверяет условие в каждой строке: 100 000 строк ради 20. B-дерево отсортировано по ключу, поэтому
база спускается от корня к листу за 3–4 шага и читает только страницы с нужными строками.

- **Запрос 2.** Составной индекс устроен под запрос: сначала колонка с равенством (`tour_id`),
  потом колонка диапазона и сортировки (`created_at`). Индекс уже отсортирован по `created_at`
  внутри тура, и отдельный `Sort` почти ничего не стоит (в плане «до» его приходится делать после чтения всей таблицы).
  Если поменять колонки местами, равенство по `tour_id` перестало бы сужать поиск.
- **Запрос 3.** Обычный индекс по `email` (он есть из-за `UNIQUE`) условие `lower(email) = ...`
  использовать не может: в индексе лежат значения `email`, а не `lower(email)`. Поэтому нужен
  функциональный индекс по самому выражению.
- **Покрывающий индекс (★).** В `reviews_tour_idx` оценка лежит рядом с ключом (`INCLUDE (rating)`),
  и запрос `avg(rating) WHERE tour_id = 2500` выполняется как `Index Only Scan` без чтения таблицы,
  0,06 мс (`Heap Fetches: 0`, потому что после загрузки был `VACUUM`).

### Когда индекс не помогает

В `demo/lab5.sql` шаги 8 и 9: индекс есть, а план всё равно `Seq Scan`.

- **Шаг 8.** `WHERE upper(email) = ...`. Индекс построен по `lower(email)`, а условие с другой
  функцией ему не соответствует. Индекс работает, только когда выражение в запросе совпадает с
  выражением в индексе.
- **Шаг 9.** `WHERE tour_id > 100` подходит 97% строк. Идти по индексу и на каждую строку
  прыгать в таблицу дороже, чем один раз прочитать таблицу подряд, поэтому планировщик выбирает `Seq Scan`.

Ещё один случай — шаг 12: `LIKE '%багаж%'` ищет по середине строки, а B-дерево и GIN по `to_tsvector`
такой поиск не обслуживают.

### Индексы на внешних ключах

| Внешний ключ | Чем покрыт |
| --- | --- |
| `bookings.tour_id` | `bookings_tour_created_idx (tour_id, created_at)`, начинается с `tour_id` |
| `bookings.client_id` | `UNIQUE (client_id, tour_id, created_at)` |
| `reviews.tour_id` | `reviews_tour_idx` |
| `reviews.client_id` | `reviews_client_idx` |
| `tours.hotel_id` | `tours_hotel_idx` |
| `tour_tag_links.tag_id` | `tour_tag_links_tag_idx` |
| `tour_tag_links.tour_id` | `PRIMARY KEY (tour_id, tag_id)` |
| `hotels.country_id` | `UNIQUE (country_id, name)` |

Индекс на внешнем ключе ускоряет `JOIN` по этой колонке и удаление родительской строки: при
`DELETE` из `clients` или `tours` база ищет дочерние строки (`ON DELETE CASCADE` и `RESTRICT`),
и без индекса это Seq Scan по дочерней таблице на каждое удаление.

### Размеры

Запрос из шагов 13–14 `demo/lab5.sql`, `pg_size_pretty`:

| Таблица | Таблица | Индексы |
| --- | --- | --- |
| `bookings` | 10 MB | 19 MB |
| `reviews` | 14 MB | 7336 kB |
| `clients` | 3928 kB | 6880 kB |

| Индекс | Размер |
| --- | --- |
| `bookings_client_id_tour_id_created_at_key` (UNIQUE) | 8368 kB |
| `bookings_tour_created_idx` | 6240 kB |
| `bookings_pkey` | 4448 kB |
| `clients_email_key` (UNIQUE) | 3640 kB |
| `reviews_tour_idx` | 2264 kB |
| `clients_email_lower_idx` | 2088 kB |
| `reviews_client_idx` | 1688 kB |
| `reviews_comment_fts_idx` (GIN) | 1136 kB |

Индексы `bookings` занимают почти вдвое больше самой таблицы, и каждый нужно обновлять при
`INSERT`, `UPDATE` и `DELETE`. Поэтому индексы создаются под конкретные запросы, а не на все колонки подряд.


### ★★ Секционирование по дате

Таблица `tickets_part` секционирована по `sold_at` (`PARTITION BY RANGE`) на 3 месячные секции
(09/2026, 10/2026, 11/2026), 120 000 строк.

| Запрос | План | Время |
| --- | --- | --- |
| `WHERE sold_at >= '2026-10-01' AND sold_at < '2026-11-01' AND session_id = 42` | `Append` → `Bitmap Index Scan` только `tickets_part_2026_10` | 0.471 мс |
| `WHERE session_id = 42` (без даты) | `Append` по всем 3 секциям | 1.439 мс |

Вывод: при условии по ключу секционирования планировщик отсекает лишние секции (partition pruning)
и читает только нужную — меньше страниц, быстрее запрос.

## Что сделано по лабам

| Лаба | Что сделано | Сценарий |
| --- | --- | --- |
| 1 | 11 таблиц, ключи, ограничения, N:M, тестовые данные | `demo/lab1.sql` |
| 2 | — | `demo/lab2.sql` |
| 3 | — | `demo/lab3.sql` |
| 4 | — | `demo/lab4.sql`, `demo/race.sql`, `demo/race_fixed.sql` |
| 5 | 202 010 броней (`generate_series`), индексы: составной, функциональный, покрывающий, GIN, на внешних ключах; планы до/после | `demo/lab5.sql` |