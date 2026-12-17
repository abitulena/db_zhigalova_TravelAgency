-- [setup] Две строки для блокировки
UPDATE tours SET price = 85000 WHERE id = 1;
UPDATE tours SET price = 45000 WHERE id = 2;

-- [A] Окно A блокирует тур 1 и ждет тур 2
BEGIN;
UPDATE tours SET price = price + 1 WHERE id = 1;
-- Даем время окну B захватить строку 2
SELECT pg_sleep(1);
UPDATE tours SET price = price + 1 WHERE id = 2;
-- expect: error deadlock

-- [B] Окно B блокирует тур 2 и ждет тур 1 (замыкает цикл)
BEGIN;
SELECT pg_sleep(0.5);
UPDATE tours SET price = price + 1 WHERE id = 2;
UPDATE tours SET price = price + 1 WHERE id = 1;
-- expect: error deadlock

-- [A] Завершаем транзакции
COMMIT;
-- [B]
ROLLBACK;

-- [cleanup]
UPDATE tours SET price = 85000 WHERE id = 1;
UPDATE tours SET price = 45000 WHERE id = 2;