-- Append-only stock evidence.
CREATE TABLE syncpos.stock_movements (
    id BIGSERIAL PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES syncpos.products(id) ON DELETE RESTRICT,
    movement_type VARCHAR(20) NOT NULL,
    quantity_delta INT NOT NULL,
    reference_uuid UUID REFERENCES syncpos.transactions(uuid) ON DELETE RESTRICT,
    reason VARCHAR(255),
    created_by BIGINT REFERENCES syncpos.users(id) ON DELETE RESTRICT,
    created_at TIMESTAMP NOT NULL DEFAULT now(),
    CONSTRAINT ck_stock_movements_type CHECK (movement_type IN ('SALE', 'ADJUSTMENT', 'CORRECTION')),
    CONSTRAINT ck_stock_movements_delta CHECK (quantity_delta <> 0)
);
