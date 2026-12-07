-- Keep the currency mapping aligned with the JPA String mapping.
ALTER TABLE syncpos.transactions
    ALTER COLUMN currency TYPE VARCHAR(3);
