-- Local-only demo data. Repeatable and idempotent.
-- Demo password for both accounts: Password123!
INSERT INTO syncpos.users (id, username, password_hash, full_name, role, active)
VALUES
    (1, 'manager', '$2b$12$NFTtMJyPZUpcpp10As92sOxNRTCvzOqxuCbJ5yrKFbavMR6bfanFK',
     'Nadia El Fassi', 'ROLE_MANAGER', TRUE),
    (2, 'cashier', '$2b$12$NFTtMJyPZUpcpp10As92sOxNRTCvzOqxuCbJ5yrKFbavMR6bfanFK',
     'Karim Bennani', 'ROLE_CASHIER', TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO syncpos.categories (id, name, description, active)
VALUES
    (1, 'Boissons', 'Boissons fraîches et eaux', TRUE),
    (2, 'Épicerie', 'Produits d''épicerie', TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO syncpos.products (id, category_id, name, barcode, price, stock_quantity, active)
VALUES
    (1, 1, 'Eau minérale 1.5L', '4006381333931', 6.50, 48, TRUE),
    (2, 1, 'Jus d''orange 1L', '5901234123457', 12.00, 24, TRUE),
    (3, 2, 'Huile d''olive 1L', '9780201379624', 85.00, 12, TRUE),
    (4, 2, 'Sucre 1kg', '8801234567893', 11.50, 30, TRUE)
ON CONFLICT (id) DO NOTHING;

-- Post-seed validation: fail loudly if fixed demo IDs or natural keys conflict with other data.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM syncpos.users
        WHERE id = 1
          AND username = 'manager'
          AND password_hash = '$2b$12$NFTtMJyPZUpcpp10As92sOxNRTCvzOqxuCbJ5yrKFbavMR6bfanFK'
          AND full_name = 'Nadia El Fassi'
          AND role = 'ROLE_MANAGER'
          AND active IS TRUE
    ) THEN
        RAISE EXCEPTION 'Demo seed conflict: syncpos.users id=1 does not match expected demo manager row';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM syncpos.users
        WHERE id = 2
          AND username = 'cashier'
          AND password_hash = '$2b$12$NFTtMJyPZUpcpp10As92sOxNRTCvzOqxuCbJ5yrKFbavMR6bfanFK'
          AND full_name = 'Karim Bennani'
          AND role = 'ROLE_CASHIER'
          AND active IS TRUE
    ) THEN
        RAISE EXCEPTION 'Demo seed conflict: syncpos.users id=2 does not match expected demo cashier row';
    END IF;
    IF EXISTS (SELECT 1 FROM syncpos.users WHERE username IN ('manager', 'cashier') AND id NOT IN (1, 2)) THEN
        RAISE EXCEPTION 'Demo seed conflict: demo username exists under unexpected id';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM syncpos.categories
        WHERE id = 1
          AND name = 'Boissons'
          AND description IS NOT DISTINCT FROM 'Boissons fraîches et eaux'
          AND active IS TRUE
    ) THEN
        RAISE EXCEPTION 'Demo seed conflict: syncpos.categories id=1 does not match expected Boissons row';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM syncpos.categories
        WHERE id = 2
          AND name = 'Épicerie'
          AND description IS NOT DISTINCT FROM 'Produits d''épicerie'
          AND active IS TRUE
    ) THEN
        RAISE EXCEPTION 'Demo seed conflict: syncpos.categories id=2 does not match expected Épicerie row';
    END IF;
    IF EXISTS (SELECT 1 FROM syncpos.categories WHERE name IN ('Boissons', 'Épicerie') AND id NOT IN (1, 2)) THEN
        RAISE EXCEPTION 'Demo seed conflict: demo category name exists under unexpected id';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM syncpos.products
        WHERE id = 1 AND category_id = 1 AND name = 'Eau minérale 1.5L'
          AND barcode = '4006381333931' AND price = 6.50::numeric(12,2)
          AND stock_quantity = 48 AND active IS TRUE
    ) OR NOT EXISTS (
        SELECT 1 FROM syncpos.products
        WHERE id = 2 AND category_id = 1 AND name = 'Jus d''orange 1L'
          AND barcode = '5901234123457' AND price = 12.00::numeric(12,2)
          AND stock_quantity = 24 AND active IS TRUE
    ) OR NOT EXISTS (
        SELECT 1 FROM syncpos.products
        WHERE id = 3 AND category_id = 2 AND name = 'Huile d''olive 1L'
          AND barcode = '9780201379624' AND price = 85.00::numeric(12,2)
          AND stock_quantity = 12 AND active IS TRUE
    ) OR NOT EXISTS (
        SELECT 1 FROM syncpos.products
        WHERE id = 4 AND category_id = 2 AND name = 'Sucre 1kg'
          AND barcode = '8801234567893' AND price = 11.50::numeric(12,2)
          AND stock_quantity = 30 AND active IS TRUE
    ) THEN
        RAISE EXCEPTION 'Demo seed conflict: demo product row does not match expected seed values';
    END IF;
    IF EXISTS (
        SELECT 1 FROM syncpos.products
        WHERE barcode IN ('4006381333931', '5901234123457', '9780201379624', '8801234567893')
          AND id NOT IN (1, 2, 3, 4)
    ) THEN
        RAISE EXCEPTION 'Demo seed conflict: demo barcode exists under unexpected id';
    END IF;
END $$;

-- Align BIGSERIAL sequences dynamically via pg_get_serial_sequence without moving backwards.
-- Assumes execution under Flyway migration lock / startup (not concurrent with external nextval()).
DO $$
DECLARE
    tbl TEXT;
    seq_name TEXT;
    max_id BIGINT;
    has_rows BOOLEAN;
    seq_last BIGINT;
    seq_called BOOLEAN;
    target_val BIGINT;
    target_called BOOLEAN;
BEGIN
    FOREACH tbl IN ARRAY ARRAY['syncpos.users', 'syncpos.categories', 'syncpos.products'] LOOP
        seq_name := pg_get_serial_sequence(tbl, 'id');
        EXECUTE format('SELECT MAX(id), EXISTS (SELECT 1 FROM %s) FROM %s', tbl, tbl)
            INTO max_id, has_rows;
        EXECUTE format('SELECT last_value, is_called FROM %s', seq_name)
            INTO seq_last, seq_called;

        target_val := GREATEST(
            COALESCE(max_id, 1),
            CASE WHEN seq_called THEN seq_last ELSE seq_last - 1 END
        );
        target_called := has_rows OR seq_called;
        PERFORM setval(seq_name, target_val, target_called);
    END LOOP;
END $$;
