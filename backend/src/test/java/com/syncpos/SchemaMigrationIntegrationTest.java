package com.syncpos;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;

import java.math.BigDecimal;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/**
 * Verifies that Flyway creates the SyncPOS schema and its critical constraints.
 */
@SpringBootTest(properties = {
        "spring.flyway.enabled=true",
        "spring.jpa.hibernate.ddl-auto=none"
})
@ActiveProfiles("test")
class SchemaMigrationIntegrationTest extends AbstractIntegrationTest {

    @Autowired
    private JdbcTemplate jdbcTemplate;

    @Test
    void flywayCreatesAllCoreTables() {
        List<String> tables = jdbcTemplate.queryForList(
                "select table_name from information_schema.tables where table_schema = 'syncpos'",
                String.class);

        assertThat(tables).contains(
                "users",
                "categories",
                "products",
                "transactions",
                "transaction_line_items",
                "stock_movements",
                "sync_batches",
                "flyway_schema_history");
    }

    @Test
    void databaseRejectsNegativeStock() {
        Long categoryId = jdbcTemplate.queryForObject(
                "insert into syncpos.categories (name) values ('Test') returning id",
                Long.class);
        Long productId = jdbcTemplate.queryForObject(
                "insert into syncpos.products (category_id, name, barcode, price, stock_quantity) "
                        + "values (?, 'Produit test', '6111234567890', ?, 0) returning id",
                Long.class,
                categoryId,
                new BigDecimal("10.00"));

        assertThatThrownBy(() -> jdbcTemplate.update(
                "update syncpos.products set stock_quantity = -1 where id = ?", productId))
                .isInstanceOf(DataIntegrityViolationException.class);
    }

    @Test
    void databaseRejectsDuplicateTransactionUuid() {
        Long cashierId = jdbcTemplate.queryForObject(
                "insert into syncpos.users (username, password_hash, full_name, role) "
                        + "values ('cashier-schema', 'hash', 'Cashier', 'ROLE_CASHIER') returning id",
                Long.class);

        String insert = "insert into syncpos.transactions "
                + "(uuid, cashier_id, device_id, client_created_at, reported_total_amount, "
                + "total_amount, payment_method) "
                + "values ('11111111-1111-4111-8111-111111111111', ?, 'POS-1', now(), 10.00, 10.00, 'CASH')";

        jdbcTemplate.update(insert, cashierId);

        assertThatThrownBy(() -> jdbcTemplate.update(insert, cashierId))
                .isInstanceOf(DataIntegrityViolationException.class);
    }
}
