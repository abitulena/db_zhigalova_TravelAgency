-- [step] Под клиентом 1 видим только его строки
SET ROLE app_client;
SET app.client_id = '1';
SELECT count(*) FROM bookings;
-- expect: value 1
RESET ROLE;

-- [step] Под клиентом 2 видим только его строки
SET ROLE app_client;
SET app.client_id = '2';
SELECT count(*) FROM bookings;
-- expect: value 1
RESET ROLE;

-- [step] Суперпользователь видит все строки (политика не действует). Точное число не важно:
-- после лабы 5 в таблице 200 000+ строк, а клиент видит одну
SELECT count(*) > 1000 FROM bookings;
-- expect: value true