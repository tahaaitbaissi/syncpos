-- Accepted sales only. The client UUID is the idempotency key.
CREATE TABLE syncpos.transactions (
    uuid UUID PRIMARY KEY,
    cashier_id BIGINT NOT NULL REFERENCES syncpos.users(id) ON DELETE RESTRICT,
    device_id VARCHAR(100) NOT NULL,
    client_created_at TIMESTAMP NOT NULL,
    received_at TIMESTAMP NOT NULL DEFAULT now(),
    reported_total_amount NUMERIC(12,2) NOT NULL,
    total_amount NUMERIC(12,2) NOT NULL,
    global_discount_amount NUMERIC(12,2) NOT NULL DEFAULT 0,
    payment_method VARCHAR(20) NOT NULL,
    currency CHAR(3) NOT NULL DEFAULT 'MAD',
    CONSTRAINT ck_transactions_reported_total CHECK (reported_total_amount >= 0),
    CONSTRAINT ck_transactions_total CHECK (total_amount >= 0),
    CONSTRAINT ck_transactions_discount CHECK (global_discount_amount >= 0),
    CONSTRAINT ck_transactions_payment CHECK (payment_method IN ('CASH', 'CARD', 'OTHER')),
    CONSTRAINT ck_transactions_currency CHECK (currency = 'MAD')
);

CREATE TABLE syncpos.transaction_line_items (
    id BIGSERIAL PRIMARY KEY,
    transaction_uuid UUID NOT NULL REFERENCES syncpos.transactions(uuid) ON DELETE CASCADE,
    product_id BIGINT NOT NULL REFERENCES syncpos.products(id) ON DELETE RESTRICT,
    product_name_snapshot VARCHAR(150) NOT NULL,
    quantity INT NOT NULL,
    unit_price NUMERIC(12,2) NOT NULL,
    discount_amount NUMERIC(12,2) NOT NULL DEFAULT 0,
    line_total NUMERIC(12,2) NOT NULL,
    CONSTRAINT ck_line_items_quantity CHECK (quantity > 0),
    CONSTRAINT ck_line_items_price CHECK (unit_price >= 0),
    CONSTRAINT ck_line_items_discount CHECK (discount_amount >= 0),
    CONSTRAINT ck_line_items_total CHECK (line_total >= 0)
);
