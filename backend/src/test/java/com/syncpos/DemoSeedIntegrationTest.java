package com.syncpos;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.core.io.ClassPathResource;
import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.transaction.support.TransactionTemplate;

import java.math.BigDecimal;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.sql.Statement;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/**
 * Verifies idempotency, sequence safety, conflict detection, and real auth/catalogue
 * behavior for R__seed_demo_data.sql against PostgreSQL.
 */
@SpringBootTest(
        webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"spring.flyway.enabled=true"})
@ActiveProfiles("test")
class DemoSeedIntegrationTest extends AbstractIntegrationTest {

    private static final List<String> DEMO_USERNAMES = List.of("manager", "cashier");
    private static final List<String> DEMO_CATEGORIES = List.of("Boissons", "Épicerie");
    private static final List<String> DEMO_BARCODES = List.of(
            "4006381333931", "5901234123457", "9780201379624", "8801234567893");

    @LocalServerPort
    private int port;

    @Autowired
    private JdbcTemplate jdbcTemplate;

    @Autowired
    private TransactionTemplate transactionTemplate;

    @Autowired
    private ObjectMapper objectMapper;

    private final HttpClient httpClient = HttpClient.newHttpClient();

    @Test
    void repeatedSeedExecutionIsIdempotentAndPreservesIntegrity() throws Exception {
        for (int run = 1; run <= 3; run++) {
            executeSeedScript();
            assertDemoStateIntact();
        }
    }

    @Test
    void sequencesHandleEmptyTableAndAdvanceAfterInsertDeleteReseed() throws Exception {
        // 1. Verify the dynamic sequence-alignment logic on an empty isolated BIGSERIAL table.
        jdbcTemplate.execute("CREATE TEMP TABLE IF NOT EXISTS seed_empty_check (id BIGSERIAL PRIMARY KEY)");
        jdbcTemplate.execute("TRUNCATE seed_empty_check RESTART IDENTITY");
        jdbcTemplate.execute("""
                DO $$
                DECLARE
                    seq_name TEXT := pg_get_serial_sequence('seed_empty_check', 'id');
                    max_id BIGINT;
                    has_rows BOOLEAN;
                    seq_last BIGINT;
                    seq_called BOOLEAN;
                BEGIN
                    SELECT MAX(id), EXISTS (SELECT 1 FROM seed_empty_check) INTO max_id, has_rows FROM seed_empty_check;
                    EXECUTE format('SELECT last_value, is_called FROM %s', seq_name) INTO seq_last, seq_called;
                    PERFORM setval(
                        seq_name,
                        GREATEST(COALESCE(max_id, 1), CASE WHEN seq_called THEN seq_last ELSE seq_last - 1 END),
                        has_rows OR seq_called
                    );
                END $$;
                """);
        Long firstEmptyId = jdbcTemplate.queryForObject(
                "INSERT INTO seed_empty_check DEFAULT VALUES RETURNING id", Long.class);
        assertThat(firstEmptyId).isEqualTo(1L);
        jdbcTemplate.execute("DROP TABLE seed_empty_check");

        // 2. Verify INSERT without explicit IDs on real tables after seed, then DELETE + re-seed + INSERT.
        Long cat1 = jdbcTemplate.queryForObject(
                "INSERT INTO syncpos.categories (name, active) VALUES ('SeedSeqCat1', TRUE) RETURNING id",
                Long.class);
        Long prod1 = jdbcTemplate.queryForObject(
                "INSERT INTO syncpos.products (category_id, name, barcode, price, stock_quantity, active) "
                        + "VALUES (?, 'SeedSeqProd1', '2990000000017', 5.00, 1, TRUE) RETURNING id",
                Long.class, cat1);
        Long user1 = jdbcTemplate.queryForObject(
                "INSERT INTO syncpos.users (username, password_hash, full_name, role, active) "
                        + "VALUES ('seed_seq_user_1', 'hash', 'Seq User', 'ROLE_CASHIER', TRUE) RETURNING id",
                Long.class);
        try {
            assertThat(cat1).isGreaterThanOrEqualTo(3L);
            assertThat(prod1).isGreaterThanOrEqualTo(5L);
            assertThat(user1).isGreaterThanOrEqualTo(3L);

            jdbcTemplate.update("DELETE FROM syncpos.products WHERE id = ?", prod1);
            jdbcTemplate.update("DELETE FROM syncpos.categories WHERE id = ?", cat1);
            jdbcTemplate.update("DELETE FROM syncpos.users WHERE id = ?", user1);

            executeSeedScript();

            Long cat2 = jdbcTemplate.queryForObject(
                    "INSERT INTO syncpos.categories (name, active) VALUES ('SeedSeqCat2', TRUE) RETURNING id",
                    Long.class);
            Long prod2 = jdbcTemplate.queryForObject(
                    "INSERT INTO syncpos.products (category_id, name, barcode, price, stock_quantity, active) "
                            + "VALUES (?, 'SeedSeqProd2', '2990000000024', 5.00, 1, TRUE) RETURNING id",
                    Long.class, cat2);
            Long user2 = jdbcTemplate.queryForObject(
                    "INSERT INTO syncpos.users (username, password_hash, full_name, role, active) "
                            + "VALUES ('seed_seq_user_2', 'hash', 'Seq User 2', 'ROLE_CASHIER', TRUE) RETURNING id",
                    Long.class);
            try {
                assertThat(cat2).isGreaterThan(cat1);
                assertThat(prod2).isGreaterThan(prod1);
                assertThat(user2).isGreaterThan(user1);
            } finally {
                jdbcTemplate.update("DELETE FROM syncpos.products WHERE id = ?", prod2);
                jdbcTemplate.update("DELETE FROM syncpos.categories WHERE id = ?", cat2);
                jdbcTemplate.update("DELETE FROM syncpos.users WHERE id = ?", user2);
            }
        } finally {
            jdbcTemplate.update("DELETE FROM syncpos.products WHERE id = ?", prod1);
            jdbcTemplate.update("DELETE FROM syncpos.categories WHERE id = ?", cat1);
            jdbcTemplate.update("DELETE FROM syncpos.users WHERE id = ?", user1);
        }

        assertDemoStateIntact();
    }

    @Test
    void sequenceAlignmentAdvancesUncalledSequenceWhenRowsAlreadyExist() throws Exception {
        jdbcTemplate.execute("CREATE TEMP TABLE IF NOT EXISTS seed_uncalled_check (id BIGSERIAL PRIMARY KEY)");
        try {
            jdbcTemplate.execute("TRUNCATE seed_uncalled_check RESTART IDENTITY");
            jdbcTemplate.update("INSERT INTO seed_uncalled_check (id) VALUES (1), (2), (5)");
            jdbcTemplate.execute(
                    "SELECT setval(pg_get_serial_sequence('seed_uncalled_check', 'id'), 1, false)");

            String seedSql = new ClassPathResource("db/seed/R__seed_demo_data.sql")
                    .getContentAsString(StandardCharsets.UTF_8);
            int alignStart = seedSql.indexOf("-- Align BIGSERIAL sequences");
            assertThat(alignStart).isGreaterThan(0);
            String alignBlock = seedSql.substring(alignStart)
                    .replace("ARRAY['syncpos.users', 'syncpos.categories', 'syncpos.products']",
                            "ARRAY['seed_uncalled_check']");

            jdbcTemplate.execute(alignBlock);

            Long nextId = jdbcTemplate.queryForObject(
                    "INSERT INTO seed_uncalled_check DEFAULT VALUES RETURNING id", Long.class);
            assertThat(nextId).isEqualTo(6L);
            assertThat(nextId).isGreaterThan(5L);
        } finally {
            jdbcTemplate.execute("DROP TABLE IF EXISTS seed_uncalled_check");
        }
    }

    @Test
    void postSeedValidationFailsLoudlyWhenFixedDemoIdConflictsWithDifferentData() {
        // Users: username, password_hash, full_name, role, active
        assertConflictRollback("UPDATE syncpos.users SET username = 'hijacked' WHERE id = 1");
        assertConflictRollback("UPDATE syncpos.users SET password_hash = '$2b$12$tampered' WHERE id = 1");
        assertConflictRollback("UPDATE syncpos.users SET full_name = 'Tampered Name' WHERE id = 1");
        assertConflictRollback("UPDATE syncpos.users SET role = 'ROLE_CASHIER' WHERE id = 1");
        assertConflictRollback("UPDATE syncpos.users SET active = FALSE WHERE id = 1");

        // Categories: name is the identity/natural key. Description and active are
        // mutable operational fields and must not fail startup after normal manager edits.
        assertConflictRollback("UPDATE syncpos.categories SET name = 'TamperedCat' WHERE id = 1");

        // Products: category_id, name and barcode are identity fields. Price, stock and
        // active change during normal use (sales, adjustments, edits) and are preserved.
        assertConflictRollback("UPDATE syncpos.products SET category_id = 2 WHERE id = 1");
        assertConflictRollback("UPDATE syncpos.products SET name = 'TamperedProd' WHERE id = 1");
        assertConflictRollback("UPDATE syncpos.products SET barcode = '9999999999999' WHERE id = 1");

        assertDemoStateIntact();
    }

    @Test
    void mutableOperationalChangesArePreservedBySeed() {
        transactionTemplate.executeWithoutResult(status -> {
            status.setRollbackOnly();
            jdbcTemplate.update(
                    "UPDATE syncpos.categories SET description = 'Changed', active = FALSE WHERE id = 1");
            jdbcTemplate.update(
                    "UPDATE syncpos.products SET price = 99.99, stock_quantity = 0, active = FALSE WHERE id = 1");

            executeSeedScript();

            Map<String, Object> category = jdbcTemplate.queryForMap(
                    "SELECT description, active FROM syncpos.categories WHERE id = 1");
            assertThat(category.get("description")).isEqualTo("Changed");
            assertThat(category.get("active")).isEqualTo(false);

            Map<String, Object> product = jdbcTemplate.queryForMap(
                    "SELECT price, stock_quantity, active FROM syncpos.products WHERE id = 1");
            assertThat((BigDecimal) product.get("price")).isEqualByComparingTo("99.99");
            assertThat(((Number) product.get("stock_quantity")).intValue()).isZero();
            assertThat(product.get("active")).isEqualTo(false);
        });
    }

    private void assertConflictRollback(String mutationSql) {
        transactionTemplate.executeWithoutResult(status -> {
            status.setRollbackOnly();
            jdbcTemplate.update(mutationSql);
            assertThatThrownBy(this::executeSeedScript)
                    .hasMessageContaining("Demo seed conflict");
        });
    }

    @Test
    void demoAccountsAuthenticateAndCatalogueEndpointsServeSeededData() throws Exception {
        String managerToken = loginAndVerifyRole("manager", "Password123!", "ROLE_MANAGER");
        String cashierToken = loginAndVerifyRole("cashier", "Password123!", "ROLE_CASHIER");
        assertThat(managerToken).isNotBlank();

        JsonNode categories = getJson("/api/v1/categories?size=100", cashierToken);
        List<String> catNames = categories.get("items").findValuesAsText("name");
        assertThat(catNames).containsAll(DEMO_CATEGORIES);

        JsonNode products = getJson("/api/v1/products?size=100", cashierToken);
        List<String> barcodes = products.get("items").findValuesAsText("barcode");
        assertThat(barcodes).containsAll(DEMO_BARCODES);
    }

    private void executeSeedScript() {
        jdbcTemplate.execute((ConnectionCallback<Void>) conn -> {
            String sql;
            try {
                sql = new ClassPathResource("db/seed/R__seed_demo_data.sql")
                        .getContentAsString(StandardCharsets.UTF_8);
            } catch (Exception e) {
                throw new IllegalStateException("Failed to read R__seed_demo_data.sql", e);
            }
            try (Statement stmt = conn.createStatement()) {
                stmt.execute(sql);
            }
            return null;
        });
    }

    private void assertDemoStateIntact() {
        assertThat(jdbcTemplate.queryForObject(
                "SELECT count(*) FROM syncpos.users WHERE username IN ('manager', 'cashier')",
                Integer.class)).isEqualTo(2);
        for (String username : DEMO_USERNAMES) {
            assertThat(jdbcTemplate.queryForObject(
                    "SELECT count(*) FROM syncpos.users WHERE username = ?", Integer.class, username))
                    .isEqualTo(1);
        }

        assertThat(jdbcTemplate.queryForObject(
                "SELECT count(*) FROM syncpos.categories WHERE name IN ('Boissons', 'Épicerie')",
                Integer.class)).isEqualTo(2);
        for (String name : DEMO_CATEGORIES) {
            assertThat(jdbcTemplate.queryForObject(
                    "SELECT count(*) FROM syncpos.categories WHERE name = ?", Integer.class, name))
                    .isEqualTo(1);
        }

        assertThat(jdbcTemplate.queryForObject(
                "SELECT count(*) FROM syncpos.products WHERE barcode IN "
                        + "('4006381333931', '5901234123457', '9780201379624', '8801234567893')",
                Integer.class)).isEqualTo(4);
        for (String barcode : DEMO_BARCODES) {
            assertThat(jdbcTemplate.queryForObject(
                    "SELECT count(*) FROM syncpos.products WHERE barcode = ?", Integer.class, barcode))
                    .isEqualTo(1);
        }

        assertThat(jdbcTemplate.queryForObject(
                "SELECT count(*) FROM syncpos.products p JOIN syncpos.categories c ON p.category_id = c.id "
                        + "WHERE p.id IN (1, 2, 3, 4)",
                Integer.class)).isEqualTo(4);

        // Full-column verification for both demo users
        assertUserRow(1L, "manager",
                "$2b$12$NFTtMJyPZUpcpp10As92sOxNRTCvzOqxuCbJ5yrKFbavMR6bfanFK",
                "Nadia El Fassi", "ROLE_MANAGER", true);
        assertUserRow(2L, "cashier",
                "$2b$12$NFTtMJyPZUpcpp10As92sOxNRTCvzOqxuCbJ5yrKFbavMR6bfanFK",
                "Karim Bennani", "ROLE_CASHIER", true);

        // Full-column verification for both demo categories
        assertCategoryRow(1L, "Boissons", "Boissons fraîches et eaux", true);
        assertCategoryRow(2L, "Épicerie", "Produits d'épicerie", true);

        // Full-column verification for all four demo products
        assertProductRow(1L, 1L, "Eau minérale 1.5L", "4006381333931", new BigDecimal("6.50"), 48, true);
        assertProductRow(2L, 1L, "Jus d'orange 1L", "5901234123457", new BigDecimal("12.00"), 24, true);
        assertProductRow(3L, 2L, "Huile d'olive 1L", "9780201379624", new BigDecimal("85.00"), 12, true);
        assertProductRow(4L, 2L, "Sucre 1kg", "8801234567893", new BigDecimal("11.50"), 30, true);
    }

    private void assertUserRow(
            long id, String username, String passwordHash, String fullName, String role, boolean active) {
        Map<String, Object> row = jdbcTemplate.queryForMap(
                "SELECT username, password_hash, full_name, role, active FROM syncpos.users WHERE id = ?", id);
        assertThat(row.get("username")).isEqualTo(username);
        assertThat(row.get("password_hash")).isEqualTo(passwordHash);
        assertThat(row.get("full_name")).isEqualTo(fullName);
        assertThat(row.get("role")).isEqualTo(role);
        assertThat(row.get("active")).isEqualTo(active);
    }

    private void assertCategoryRow(long id, String name, String description, boolean active) {
        Map<String, Object> row = jdbcTemplate.queryForMap(
                "SELECT name, description, active FROM syncpos.categories WHERE id = ?", id);
        assertThat(row.get("name")).isEqualTo(name);
        assertThat(row.get("description")).isEqualTo(description);
        assertThat(row.get("active")).isEqualTo(active);
    }

    private void assertProductRow(
            long id, long categoryId, String name, String barcode,
            BigDecimal price, int stockQuantity, boolean active) {
        Map<String, Object> row = jdbcTemplate.queryForMap(
                "SELECT category_id, name, barcode, price, stock_quantity, active FROM syncpos.products WHERE id = ?",
                id);
        assertThat(((Number) row.get("category_id")).longValue()).isEqualTo(categoryId);
        assertThat(row.get("name")).isEqualTo(name);
        assertThat(row.get("barcode")).isEqualTo(barcode);
        assertThat((BigDecimal) row.get("price")).isEqualByComparingTo(price);
        assertThat(((Number) row.get("stock_quantity")).intValue()).isEqualTo(stockQuantity);
        assertThat(row.get("active")).isEqualTo(active);
    }

    private String loginAndVerifyRole(String username, String password, String expectedRole)
            throws Exception {
        HttpRequest loginReq = HttpRequest.newBuilder()
                .uri(URI.create("http://localhost:" + port + "/api/v1/auth/login"))
                .header("Content-Type", "application/json")
                .POST(HttpRequest.BodyPublishers.ofString(
                        "{\"username\":\"" + username + "\",\"password\":\"" + password + "\"}"))
                .build();
        HttpResponse<String> loginResp =
                httpClient.send(loginReq, HttpResponse.BodyHandlers.ofString());
        assertThat(loginResp.statusCode()).isEqualTo(200);
        JsonNode loginJson = objectMapper.readTree(loginResp.body());
        String token = loginJson.get("access_token").asText();

        JsonNode me = getJson("/api/v1/auth/me", token);
        assertThat(me.get("username").asText()).isEqualTo(username);
        assertThat(me.get("role").asText()).isEqualTo(expectedRole);
        return token;
    }

    private JsonNode getJson(String path, String token) throws Exception {
        HttpRequest req = HttpRequest.newBuilder()
                .uri(URI.create("http://localhost:" + port + path))
                .header("Accept", "application/json")
                .header("Authorization", "Bearer " + token)
                .GET()
                .build();
        HttpResponse<String> resp = httpClient.send(req, HttpResponse.BodyHandlers.ofString());
        assertThat(resp.statusCode()).isEqualTo(200);
        return objectMapper.readTree(resp.body());
    }
}

