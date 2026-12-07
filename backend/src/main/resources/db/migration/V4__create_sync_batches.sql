-- Optional batch evidence; the transaction UUID remains the idempotency guard.
CREATE TABLE syncpos.sync_batches (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    cashier_id BIGINT NOT NULL REFERENCES syncpos.users(id) ON DELETE RESTRICT,
    device_id VARCHAR(100) NOT NULL,
    sync_timestamp TIMESTAMP NOT NULL,
    received_at TIMESTAMP NOT NULL DEFAULT now(),
    transaction_count INT NOT NULL,
    accepted_count INT NOT NULL DEFAULT 0,
    duplicate_count INT NOT NULL DEFAULT 0,
    rejected_count INT NOT NULL DEFAULT 0,
    CONSTRAINT ck_sync_batches_transaction_count CHECK (transaction_count >= 0),
    CONSTRAINT ck_sync_batches_accepted_count CHECK (accepted_count >= 0),
    CONSTRAINT ck_sync_batches_duplicate_count CHECK (duplicate_count >= 0),
    CONSTRAINT ck_sync_batches_rejected_count CHECK (rejected_count >= 0)
);
