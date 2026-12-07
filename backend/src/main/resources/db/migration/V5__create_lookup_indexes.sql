CREATE INDEX idx_products_category_active
    ON syncpos.products (category_id, active);

CREATE INDEX idx_transactions_cashier_received
    ON syncpos.transactions (cashier_id, received_at DESC);

CREATE INDEX idx_transactions_received
    ON syncpos.transactions (received_at DESC);

CREATE INDEX idx_line_items_transaction
    ON syncpos.transaction_line_items (transaction_uuid);

CREATE INDEX idx_line_items_product
    ON syncpos.transaction_line_items (product_id);

CREATE INDEX idx_stock_movements_product_created
    ON syncpos.stock_movements (product_id, created_at DESC);

CREATE INDEX idx_stock_movements_reference
    ON syncpos.stock_movements (reference_uuid);

CREATE INDEX idx_sync_batches_cashier_received
    ON syncpos.sync_batches (cashier_id, received_at DESC);
