-- Local-only demo data. Repeatable and idempotent.
-- Demo password for both accounts: Password123!
INSERT INTO syncpos.users (id, username, password_hash, full_name, role, active)
VALUES
    (1, 'manager', '$2b$12$NFTtMJyPZUpcpp10As92sOxNRTCvzOqxuCbJ5yrKFbavMR6bfanFK',
     'Nadia El Fassi', 'ROLE_MANAGER', TRUE),
    (2, 'cashier', '$2b$12$NFTtMJyPZUpcpp10As92sOxNRTCvzOqxuCbJ5yrKFbavMR6bfanFK',
     'Karim Bennani', 'ROLE_CASHIER', TRUE)
ON CONFLICT DO NOTHING;

INSERT INTO syncpos.categories (id, name, description, active)
VALUES
    (1, 'Boissons', 'Boissons fraîches et eaux', TRUE),
    (2, 'Épicerie', 'Produits d''épicerie', TRUE)
ON CONFLICT DO NOTHING;

INSERT INTO syncpos.products (id, category_id, name, barcode, price, stock_quantity, active)
VALUES
    (1, 1, 'Eau minérale 1.5L', '4006381333931', 6.50, 48, TRUE),
    (2, 1, 'Jus d''orange 1L', '5901234123457', 12.00, 24, TRUE),
    (3, 2, 'Huile d''olive 1L', '9780201379624', 85.00, 12, TRUE),
    (4, 2, 'Sucre 1kg', '8801234567893', 11.50, 30, TRUE)
ON CONFLICT DO NOTHING;

SELECT setval(pg_get_serial_sequence('syncpos.users', 'id'),
              (SELECT max(id) FROM syncpos.users));
SELECT setval(pg_get_serial_sequence('syncpos.categories', 'id'),
              (SELECT max(id) FROM syncpos.categories));
SELECT setval(pg_get_serial_sequence('syncpos.products', 'id'),
              (SELECT max(id) FROM syncpos.products));
