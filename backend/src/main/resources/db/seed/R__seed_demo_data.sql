-- Local-only demo data. Repeatable and idempotent.
-- Demo password for both accounts: Password123!
DO $$
DECLARE
    c_demo_hash     CONSTANT VARCHAR(255) := '$2b$12$NFTtMJyPZUpcpp10As92sOxNRTCvzOqxuCbJ5yrKFbavMR6bfanFK';
    c_mgr_user      CONSTANT VARCHAR(100) := 'manager';
    c_cashier_user  CONSTANT VARCHAR(100) := 'cashier';
    c_cat_drinks    CONSTANT VARCHAR(100) := 'Boissons';
    c_cat_grocery   CONSTANT VARCHAR(100) := 'Épicerie';
    c_bc_water      CONSTANT VARCHAR(13)  := '4006381333931';
    c_bc_juice      CONSTANT VARCHAR(13)  := '5901234123457';
    c_bc_oil        CONSTANT VARCHAR(13)  := '9780201379624';
    c_bc_sugar      CONSTANT VARCHAR(13)  := '8801234567893';
BEGIN
    INSERT INTO syncpos.users (id, username, password_hash, full_name, role, active)
    VALUES
        (1, c_mgr_user, c_demo_hash, 'Nadia El Fassi', 'ROLE_MANAGER', TRUE),
        (2, c_cashier_user, c_demo_hash, 'Karim Bennani', 'ROLE_CASHIER', TRUE)
    ON CONFLICT (id) DO NOTHING;

    INSERT INTO syncpos.categories (id, name, description, active)
    VALUES
        (1, c_cat_drinks, 'Boissons fraîches et eaux', TRUE),
        (2, c_cat_grocery, 'Produits d''épicerie', TRUE)
    ON CONFLICT (id) DO NOTHING;

    INSERT INTO syncpos.products (id, category_id, name, barcode, price, stock_quantity, active)
    VALUES
        (1, 1, 'Eau minérale 1.5L', c_bc_water, 6.50, 48, TRUE),
        (2, 1, 'Jus d''orange 1L', c_bc_juice, 12.00, 24, TRUE),
        (3, 2, 'Huile d''olive 1L', c_bc_oil, 85.00, 12, TRUE),
        (4, 2, 'Sucre 1kg', c_bc_sugar, 11.50, 30, TRUE)
    ON CONFLICT (id) DO NOTHING;

    -- Post-seed validation: fail loudly if fixed demo IDs or natural keys conflict with other data.
    IF NOT EXISTS (
        SELECT 1 FROM syncpos.users
        WHERE id = 1
          AND username = c_mgr_user
          AND password_hash = c_demo_hash
          AND full_name = 'Nadia El Fassi'
          AND role = 'ROLE_MANAGER'
          AND active IS TRUE
    ) THEN
        RAISE EXCEPTION 'Demo seed conflict: syncpos.users id=1 does not match expected demo manager row';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM syncpos.users
        WHERE id = 2
          AND username = c_cashier_user
          AND password_hash = c_demo_hash
          AND full_name = 'Karim Bennani'
          AND role = 'ROLE_CASHIER'
          AND active IS TRUE
    ) THEN
        RAISE EXCEPTION 'Demo seed conflict: syncpos.users id=2 does not match expected demo cashier row';
    END IF;
    IF EXISTS (SELECT 1 FROM syncpos.users WHERE username IN (c_mgr_user, c_cashier_user) AND id NOT IN (1, 2)) THEN
        RAISE EXCEPTION 'Demo seed conflict: demo username exists under unexpected id';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM syncpos.categories
        WHERE id = 1
          AND name = c_cat_drinks
          AND description IS NOT DISTINCT FROM 'Boissons fraîches et eaux'
          AND active IS TRUE
    ) THEN
        RAISE EXCEPTION 'Demo seed conflict: syncpos.categories id=1 does not match expected Boissons row';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM syncpos.categories
        WHERE id = 2
          AND name = c_cat_grocery
          AND description IS NOT DISTINCT FROM 'Produits d''épicerie'
          AND active IS TRUE
    ) THEN
        RAISE EXCEPTION 'Demo seed conflict: syncpos.categories id=2 does not match expected Épicerie row';
    END IF;
    IF EXISTS (SELECT 1 FROM syncpos.categories WHERE name IN (c_cat_drinks, c_cat_grocery) AND id NOT IN (1, 2)) THEN
        RAISE EXCEPTION 'Demo seed conflict: demo category name exists under unexpected id';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM syncpos.products
        WHERE id = 1 AND category_id = 1 AND name = 'Eau minérale 1.5L'
          AND barcode = c_bc_water AND price = 6.50::numeric(12,2)
          AND stock_quantity = 48 AND active IS TRUE
    ) OR NOT EXISTS (
        SELECT 1 FROM syncpos.products
        WHERE id = 2 AND category_id = 1 AND name = 'Jus d''orange 1L'
          AND barcode = c_bc_juice AND price = 12.00::numeric(12,2)
          AND stock_quantity = 24 AND active IS TRUE
    ) OR NOT EXISTS (
        SELECT 1 FROM syncpos.products
        WHERE id = 3 AND category_id = 2 AND name = 'Huile d''olive 1L'
          AND barcode = c_bc_oil AND price = 85.00::numeric(12,2)
          AND stock_quantity = 12 AND active IS TRUE
    ) OR NOT EXISTS (
        SELECT 1 FROM syncpos.products
        WHERE id = 4 AND category_id = 2 AND name = 'Sucre 1kg'
          AND barcode = c_bc_sugar AND price = 11.50::numeric(12,2)
          AND stock_quantity = 30 AND active IS TRUE
    ) THEN
        RAISE EXCEPTION 'Demo seed conflict: demo product row does not match expected seed values';
    END IF;
    IF EXISTS (
        SELECT 1 FROM syncpos.products
        WHERE barcode IN (c_bc_water, c_bc_juice, c_bc_oil, c_bc_sugar)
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
