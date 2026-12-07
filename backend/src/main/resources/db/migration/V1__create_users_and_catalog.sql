CREATE SCHEMA IF NOT EXISTS syncpos;

-- Users are cashiers or managers. The MVP keeps one role per user.
CREATE TABLE syncpos.users (
    id BIGSERIAL PRIMARY KEY,
    username VARCHAR(100) NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    full_name VARCHAR(150) NOT NULL,
    role VARCHAR(30) NOT NULL,
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP NOT NULL DEFAULT now(),
    CONSTRAINT uq_users_username UNIQUE (username),
    CONSTRAINT ck_users_role CHECK (role IN ('ROLE_CASHIER', 'ROLE_MANAGER'))
);

CREATE TABLE syncpos.categories (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    description VARCHAR(255),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP NOT NULL DEFAULT now()
);

CREATE TABLE syncpos.products (
    id BIGSERIAL PRIMARY KEY,
    category_id BIGINT REFERENCES syncpos.categories(id) ON DELETE RESTRICT,
    name VARCHAR(150) NOT NULL,
    barcode VARCHAR(13) NOT NULL,
    price NUMERIC(12,2) NOT NULL,
    stock_quantity INT NOT NULL DEFAULT 0,
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP NOT NULL DEFAULT now(),
    updated_at TIMESTAMP NOT NULL DEFAULT now(),
    CONSTRAINT uq_products_barcode UNIQUE (barcode),
    CONSTRAINT ck_products_price CHECK (price >= 0),
    CONSTRAINT ck_products_stock CHECK (stock_quantity >= 0),
    CONSTRAINT ck_products_barcode CHECK (barcode ~ '^[0-9]{8,13}$')
);
