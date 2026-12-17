package com.syncpos;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.syncpos.config.SyncPosProperties;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;

import javax.crypto.SecretKey;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.LocalDate;
import java.util.Date;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.atomic.AtomicInteger;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Real-HTTP end-to-end tests covering E2E-01 through E2E-05 against PostgreSQL.
 */
@SpringBootTest(
        webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"spring.flyway.enabled=true"})
@ActiveProfiles("test")
class OfflineToOnlineE2EIntegrationTest extends AbstractIntegrationTest {

    private static final AtomicInteger BARCODE_SEQ = new AtomicInteger(100000);

    @LocalServerPort
    private int port;

    private final HttpClient httpClient = HttpClient.newHttpClient();

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private JdbcTemplate jdbcTemplate;

    @Autowired
    private SyncPosProperties properties;

    @Test
    void e2e01_loginSyncStockReconciliationAndSalesReport() throws Exception {
        String managerToken = login("manager", "Password123!");
        String cashierToken = login("cashier", "Password123!");

        long productId = createProduct(managerToken, 10, "15.00");
        JsonNode beforeReport = salesReport(managerToken);
        int beforeCount = beforeReport.get("totals").get("transaction_count").asInt();
        double beforeNet = beforeReport.get("totals").get("net_sales").asDouble();

        UUID saleUuid = UUID.randomUUID();
        String batch = batchJson("POS-E2E-01", saleUuid, productId, 2, "15.00", "30.00");
        ApiResponse syncResponse = postJson(
                "/api/v1/sync/transactions", cashierToken, batch);
        assertThat(syncResponse.status()).isEqualTo(HttpStatus.OK.value());
        assertThat(syncResponse.body().get("summary").get("accepted").asInt()).isEqualTo(1);
        assertThat(syncResponse.body().get("results").get(0).get("status").asText())
                .isEqualTo("ACCEPTED");

        assertThat(stock(cashierToken, productId)).isEqualTo(8);
        assertThat(jdbcTemplate.queryForObject(
                "select count(*) from syncpos.transactions where uuid = ?",
                Long.class, saleUuid)).isEqualTo(1L);

        JsonNode afterReport = salesReport(managerToken);
        assertThat(afterReport.get("totals").get("transaction_count").asInt())
                .isEqualTo(beforeCount + 1);
        assertThat(afterReport.get("totals").get("net_sales").asDouble())
                .isEqualTo(beforeNet + 30.00);
    }

    @Test
    void e2e02_twoDevicesSellLastUnitConcurrently() throws Exception {
        String managerToken = login("manager", "Password123!");
        String cashierToken = login("cashier", "Password123!");
        long productId = createProduct(managerToken, 1, "10.00");

        String batchA = batchJson("POS-DEV-A", UUID.randomUUID(), productId, 1, "10.00", "10.00");
        String batchB = batchJson("POS-DEV-B", UUID.randomUUID(), productId, 1, "10.00", "10.00");

        CountDownLatch start = new CountDownLatch(1);
        ExecutorService executor = Executors.newFixedThreadPool(2);
        try {
            Future<ApiResponse> futureA = executor.submit(() -> {
                start.await();
                return postJson("/api/v1/sync/transactions", cashierToken, batchA);
            });
            Future<ApiResponse> futureB = executor.submit(() -> {
                start.await();
                return postJson("/api/v1/sync/transactions", cashierToken, batchB);
            });
            start.countDown();

            ApiResponse respA = futureA.get();
            ApiResponse respB = futureB.get();
            assertThat(respA.status()).isEqualTo(HttpStatus.OK.value());
            assertThat(respB.status()).isEqualTo(HttpStatus.OK.value());

            List<String> statuses = List.of(
                    respA.body().get("results").get(0).get("status").asText(),
                    respB.body().get("results").get(0).get("status").asText());
            assertThat(statuses).containsExactlyInAnyOrder("ACCEPTED", "REJECTED");
        } finally {
            executor.shutdownNow();
        }

        assertThat(stock(managerToken, productId)).isZero();
    }

    @Test
    void e2e03_replaySameBatchIsDuplicateWithoutSecondDecrement() throws Exception {
        String managerToken = login("manager", "Password123!");
        String cashierToken = login("cashier", "Password123!");
        long productId = createProduct(managerToken, 10, "12.00");

        UUID saleUuid = UUID.randomUUID();
        String batch = batchJson("POS-E2E-03", saleUuid, productId, 2, "12.00", "24.00");

        ApiResponse first = postJson("/api/v1/sync/transactions", cashierToken, batch);
        assertThat(first.status()).isEqualTo(HttpStatus.OK.value());
        assertThat(first.body().get("results").get(0).get("status").asText())
                .isEqualTo("ACCEPTED");
        assertThat(stock(cashierToken, productId)).isEqualTo(8);

        ApiResponse replay = postJson("/api/v1/sync/transactions", cashierToken, batch);
        assertThat(replay.status()).isEqualTo(HttpStatus.OK.value());
        assertThat(replay.body().get("summary").get("duplicate").asInt()).isEqualTo(1);
        assertThat(replay.body().get("results").get(0).get("status").asText())
                .isEqualTo("DUPLICATE");
        assertThat(stock(cashierToken, productId)).isEqualTo(8);
    }

    @Test
    void e2e04_expiredJwtReturnsUnauthorizedAndReloginRestoresSync() throws Exception {
        String managerToken = login("manager", "Password123!");
        long productId = createProduct(managerToken, 5, "5.00");

        SecretKey key = Keys.hmacShaKeyFor(
                properties.getJwt().getSecret().getBytes(StandardCharsets.UTF_8));
        String expiredJwt = Jwts.builder()
                .subject("2")
                .claim("username", "cashier")
                .claim("role", "ROLE_CASHIER")
                .issuedAt(Date.from(Instant.now().minusSeconds(3600)))
                .expiration(Date.from(Instant.now().minusSeconds(60)))
                .signWith(key)
                .compact();

        UUID saleUuid = UUID.randomUUID();
        String batch = batchJson("POS-E2E-04", saleUuid, productId, 1, "5.00", "5.00");

        ApiResponse unauthorized = postJson(
                "/api/v1/sync/transactions", expiredJwt, batch);
        assertThat(unauthorized.status()).isEqualTo(HttpStatus.UNAUTHORIZED.value());
        assertThat(stock(managerToken, productId)).isEqualTo(5);

        String freshCashierToken = login("cashier", "Password123!");
        ApiResponse restored = postJson(
                "/api/v1/sync/transactions", freshCashierToken, batch);
        assertThat(restored.status()).isEqualTo(HttpStatus.OK.value());
        assertThat(restored.body().get("results").get(0).get("status").asText())
                .isEqualTo("ACCEPTED");
        assertThat(stock(freshCashierToken, productId)).isEqualTo(4);
    }

    @Test
    void e2e05_managerAdjustsStockCashierRefreshesAndSellsUpdatedQuantity() throws Exception {
        String managerToken = login("manager", "Password123!");
        String cashierToken = login("cashier", "Password123!");
        long productId = createProduct(managerToken, 5, "8.00");

        ApiResponse adjusted = postJson(
                "/api/v1/products/" + productId + "/stock-adjustments",
                managerToken,
                "{\"delta\":7,\"reason\":\"E2E-05 restock\"}");
        assertThat(adjusted.status()).isEqualTo(HttpStatus.OK.value());
        assertThat(adjusted.body().get("stock_quantity").asInt()).isEqualTo(12);

        ApiResponse refreshed = getJson(
                "/api/v1/products/" + productId, cashierToken);
        assertThat(refreshed.status()).isEqualTo(HttpStatus.OK.value());
        assertThat(refreshed.body().get("stock_quantity").asInt()).isEqualTo(12);

        String batch = batchJson(
                "POS-E2E-05", UUID.randomUUID(), productId, 10, "8.00", "80.00");
        ApiResponse synced = postJson(
                "/api/v1/sync/transactions", cashierToken, batch);
        assertThat(synced.status()).isEqualTo(HttpStatus.OK.value());
        assertThat(synced.body().get("results").get(0).get("status").asText())
                .isEqualTo("ACCEPTED");
        assertThat(stock(cashierToken, productId)).isEqualTo(2);
    }

    private String login(String username, String password) throws Exception {
        ApiResponse response = postJson(
                "/api/v1/auth/login",
                null,
                "{\"username\":\"" + username + "\",\"password\":\"" + password + "\"}");
        assertThat(response.status()).isEqualTo(HttpStatus.OK.value());
        return response.body().get("access_token").asText();
    }

    private long createProduct(String managerToken, int stock, String price) throws Exception {
        String barcode = nextEan13();
        String body = "{\"category_id\":1,\"name\":\"E2E " + barcode + "\","
                + "\"barcode\":\"" + barcode + "\",\"price\":" + price + ","
                + "\"stock_quantity\":" + stock + "}";
        ApiResponse response = postJson("/api/v1/products", managerToken, body);
        assertThat(response.status()).isEqualTo(HttpStatus.CREATED.value());
        return response.body().get("id").asLong();
    }

    private int stock(String token, long productId) throws Exception {
        ApiResponse response = getJson("/api/v1/products/" + productId + "/stock", token);
        assertThat(response.status()).isEqualTo(HttpStatus.OK.value());
        return response.body().get("stock_quantity").asInt();
    }

    private JsonNode salesReport(String managerToken) throws Exception {
        LocalDate today = LocalDate.now();
        String path = "/api/v1/reports/sales?from=" + today.minusDays(1)
                + "&to=" + today.plusDays(1) + "&group_by=day";
        ApiResponse response = getJson(path, managerToken);
        assertThat(response.status()).isEqualTo(HttpStatus.OK.value());
        return response.body();
    }

    private ApiResponse postJson(String path, String token, String json) throws Exception {
        HttpRequest.Builder builder = HttpRequest.newBuilder()
                .uri(URI.create("http://localhost:" + port + path))
                .header("Content-Type", "application/json")
                .header("Accept", "application/json")
                .POST(HttpRequest.BodyPublishers.ofString(json));
        if (token != null) {
            builder.header("Authorization", "Bearer " + token);
        }
        HttpResponse<String> response =
                httpClient.send(builder.build(), HttpResponse.BodyHandlers.ofString());
        JsonNode body = response.body().isBlank() ? null : objectMapper.readTree(response.body());
        return new ApiResponse(response.statusCode(), body);
    }

    private ApiResponse getJson(String path, String token) throws Exception {
        HttpRequest.Builder builder = HttpRequest.newBuilder()
                .uri(URI.create("http://localhost:" + port + path))
                .header("Accept", "application/json")
                .GET();
        if (token != null) {
            builder.header("Authorization", "Bearer " + token);
        }
        HttpResponse<String> response =
                httpClient.send(builder.build(), HttpResponse.BodyHandlers.ofString());
        JsonNode body = response.body().isBlank() ? null : objectMapper.readTree(response.body());
        return new ApiResponse(response.statusCode(), body);
    }

    private record ApiResponse(int status, JsonNode body) {}

    private String batchJson(
            String deviceId, UUID uuid, long productId, int qty, String unitPrice, String total) {
        return "{\"device_id\":\"" + deviceId + "\","
                + "\"sync_timestamp\":\"2026-12-15T18:00:00Z\","
                + "\"transactions\":[{"
                + "\"uuid\":\"" + uuid + "\","
                + "\"client_created_at\":\"2026-12-15T17:59:00Z\","
                + "\"reported_total_amount\":" + total + ","
                + "\"global_discount_amount\":0.00,"
                + "\"payment_method\":\"CASH\","
                + "\"line_items\":[{"
                + "\"product_id\":" + productId + ","
                + "\"quantity\":" + qty + ","
                + "\"unit_price\":" + unitPrice + ","
                + "\"discount_amount\":0.00"
                + "}]}]}";
    }

    private String nextEan13() {
        String base12 = String.format("210%09d", BARCODE_SEQ.incrementAndGet());
        int sum = 0;
        for (int i = 0; i < 12; i++) {
            int digit = base12.charAt(i) - '0';
            sum += (i % 2 == 0) ? digit : digit * 3;
        }
        int check = (10 - (sum % 10)) % 10;
        return base12 + check;
    }
}

