package com.syncpos;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.syncpos.api.dto.SyncBatchRequest;
import com.syncpos.api.dto.SyncBatchResponse;
import com.syncpos.api.dto.SyncLineItemRequest;
import com.syncpos.api.dto.SyncTransactionRequest;
import com.syncpos.domain.enums.PaymentMethod;
import com.syncpos.service.SyncService;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Batch sync, idempotence, totals, stock and mixed results.
 */
@SpringBootTest(properties = {"spring.flyway.enabled=true"})
@AutoConfigureMockMvc
@ActiveProfiles("test")
class SyncControllerIntegrationTest extends AbstractIntegrationTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private JdbcTemplate jdbcTemplate;

    @Autowired
    private SyncService syncService;

    @Test
    void acceptsSaleAndReplaysAsDuplicate() throws Exception {
        String manager = login("manager", "Password123!");
        String cashier = login("cashier", "Password123!");
        long productId = createProduct(manager, "700000000001", 10);
        UUID saleId = UUID.randomUUID();
        String body = batchJson(saleId, productId, 2, "10.00", "20.00");

        mockMvc.perform(post("/api/v1/sync/transactions")
                        .header(HttpHeaders.AUTHORIZATION, bearer(cashier))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.summary.accepted").value(1))
                .andExpect(jsonPath("$.results[0].status").value("ACCEPTED"))
                .andExpect(jsonPath("$.results[0].total_amount").value(20.00));

        assertThat(stock(cashier, productId)).isEqualTo(8);
        assertThat(jdbcTemplate.queryForObject(
                "select cashier_id from syncpos.transactions where uuid = ?",
                Long.class, saleId)).isEqualTo(2L);

        mockMvc.perform(post("/api/v1/sync/transactions")
                        .header(HttpHeaders.AUTHORIZATION, bearer(cashier))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.summary.duplicate").value(1))
                .andExpect(jsonPath("$.results[0].status").value("DUPLICATE"));

        assertThat(stock(cashier, productId)).isEqualTo(8);
    }

    @Test
    void mixedBatchAcceptsValidAndRejectsInsufficientStock() throws Exception {
        String manager = login("manager", "Password123!");
        String cashier = login("cashier", "Password123!");
        long validProduct = createProduct(manager, "700000000002", 10);
        long emptyProduct = createProduct(manager, "700000000003", 1);

        String body = "{\"device_id\":\"POS-TEST\",\"sync_timestamp\":\"2026-12-07T18:00:00Z\","
                + "\"transactions\":["
                + transactionJson(UUID.randomUUID(), validProduct, 2, "10.00", "20.00") + ","
                + transactionJson(UUID.randomUUID(), emptyProduct, 2, "10.00", "20.00")
                + "]}";

        mockMvc.perform(post("/api/v1/sync/transactions")
                        .header(HttpHeaders.AUTHORIZATION, bearer(cashier))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.summary.accepted").value(1))
                .andExpect(jsonPath("$.summary.rejected").value(1))
                .andExpect(jsonPath("$.results[0].status").value("ACCEPTED"))
                .andExpect(jsonPath("$.results[1].status").value("REJECTED"))
                .andExpect(jsonPath("$.results[1].error_code").value("INSUFFICIENT_STOCK"));

        assertThat(stock(cashier, validProduct)).isEqualTo(8);
        assertThat(stock(cashier, emptyProduct)).isEqualTo(1);
    }

    @Test
    void totalMismatchRejectsAndLeavesStock() throws Exception {
        String manager = login("manager", "Password123!");
        String cashier = login("cashier", "Password123!");
        long productId = createProduct(manager, "700000000004", 5);
        String body = batchJson(UUID.randomUUID(), productId, 2, "10.00", "5.00");

        mockMvc.perform(post("/api/v1/sync/transactions")
                        .header(HttpHeaders.AUTHORIZATION, bearer(cashier))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.summary.rejected").value(1))
                .andExpect(jsonPath("$.results[0].error_code").value("TOTAL_MISMATCH"));

        assertThat(stock(cashier, productId)).isEqualTo(5);
    }

    @Test
    void oversizedBatchIsRejectedBeforeProcessing() throws Exception {
        String manager = login("manager", "Password123!");
        String cashier = login("cashier", "Password123!");
        long productId = createProduct(manager, "700000000005", 100);

        StringBuilder transactions = new StringBuilder();
        for (int index = 0; index < 101; index++) {
            if (index > 0) {
                transactions.append(',');
            }
            transactions.append(transactionJson(
                    UUID.randomUUID(), productId, 1, "1.00", "1.00"));
        }
        String body = "{\"device_id\":\"POS-TEST\",\"sync_timestamp\":\"2026-12-07T18:00:00Z\","
                + "\"transactions\":[" + transactions + "]}";

        mockMvc.perform(post("/api/v1/sync/transactions")
                        .header(HttpHeaders.AUTHORIZATION, bearer(cashier))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.error_code").value("SYNC_BATCH_TOO_LARGE"));
    }

    @Test
    void managerCannotUseCashierSyncEndpoint() throws Exception {
        String manager = login("manager", "Password123!");
        long productId = createProduct(manager, "700000000006", 5);
        String body = batchJson(UUID.randomUUID(), productId, 1, "1.00", "1.00");

        mockMvc.perform(post("/api/v1/sync/transactions")
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isForbidden());
    }

    @Test
    void concurrentDuplicateIsAcceptedOnce() throws Exception {
        String manager = login("manager", "Password123!");
        long productId = createProduct(manager, "700000000007", 10);
        UUID saleId = UUID.randomUUID();
        SyncBatchRequest request = new SyncBatchRequest(
                "POS-TEST",
                Instant.parse("2026-12-07T18:00:00Z"),
                List.of(new SyncTransactionRequest(
                        saleId,
                        Instant.parse("2026-12-07T17:59:00Z"),
                        new BigDecimal("20.00"),
                        BigDecimal.ZERO,
                        PaymentMethod.CASH,
                        List.of(new SyncLineItemRequest(
                                productId, 2, new BigDecimal("10.00"), BigDecimal.ZERO)))));

        CountDownLatch start = new CountDownLatch(1);
        ExecutorService executor = Executors.newFixedThreadPool(2);
        try {
            Future<SyncBatchResponse> first = executor.submit(() -> {
                start.await();
                return syncService.processBatch(2L, request);
            });
            Future<SyncBatchResponse> second = executor.submit(() -> {
                start.await();
                return syncService.processBatch(2L, request);
            });
            start.countDown();

            List<String> statuses = List.of(
                    first.get().results().getFirst().status(),
                    second.get().results().getFirst().status());
            assertThat(statuses).containsExactlyInAnyOrder("ACCEPTED", "DUPLICATE");
        } finally {
            executor.shutdownNow();
        }

        assertThat(jdbcTemplate.queryForObject(
                "select count(*) from syncpos.transactions where uuid = ?",
                Long.class, saleId)).isEqualTo(1L);
        assertThat(stock(manager, productId)).isEqualTo(8);
    }

    @Test
    void concurrentLastUnitIsAcceptedAtMostOnce() throws Exception {
        String manager = login("manager", "Password123!");
        long productId = createProduct(manager, "700000000008", 1);

        SyncBatchRequest firstRequest = singleSaleRequest(
                UUID.randomUUID(), productId, "10.00");
        SyncBatchRequest secondRequest = singleSaleRequest(
                UUID.randomUUID(), productId, "10.00");

        CountDownLatch start = new CountDownLatch(1);
        ExecutorService executor = Executors.newFixedThreadPool(2);
        try {
            Future<SyncBatchResponse> first = executor.submit(() -> {
                start.await();
                return syncService.processBatch(2L, firstRequest);
            });
            Future<SyncBatchResponse> second = executor.submit(() -> {
                start.await();
                return syncService.processBatch(2L, secondRequest);
            });
            start.countDown();

            List<String> statuses = List.of(
                    first.get().results().getFirst().status(),
                    second.get().results().getFirst().status());
            assertThat(statuses).containsExactlyInAnyOrder("ACCEPTED", "REJECTED");
            assertThat(statuses).contains("REJECTED");
        } finally {
            executor.shutdownNow();
        }

        assertThat(stock(manager, productId)).isZero();
        assertThat(jdbcTemplate.queryForObject(
                "select count(*) from syncpos.transactions where uuid in (?, ?)",
                Long.class,
                firstRequest.transactions().getFirst().uuid(),
                secondRequest.transactions().getFirst().uuid())).isEqualTo(1L);
    }

    private int stock(String token, long productId) throws Exception {
        MvcResult result = mockMvc.perform(get("/api/v1/products/" + productId + "/stock")
                        .header(HttpHeaders.AUTHORIZATION, bearer(token)))
                .andExpect(status().isOk())
                .andReturn();
        return objectMapper.readTree(result.getResponse().getContentAsString())
                .get("stock_quantity").asInt();
    }

    private long createProduct(String token, String base12, int stock) throws Exception {
        String barcode = ean13(base12);
        MvcResult result = mockMvc.perform(post("/api/v1/products")
                        .header(HttpHeaders.AUTHORIZATION, bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{"
                                + "\"category_id\":1,"
                                + "\"name\":\"Sync product " + barcode + "\","
                                + "\"barcode\":\"" + barcode + "\","
                                + "\"price\":10.00,"
                                + "\"stock_quantity\":" + stock
                                + "}"))
                .andExpect(status().isCreated())
                .andReturn();
        return objectMapper.readTree(result.getResponse().getContentAsString()).get("id").asLong();
    }

    private String batchJson(
            UUID uuid, long productId, int quantity, String unitPrice, String reportedTotal) {
        return "{\"device_id\":\"POS-TEST\",\"sync_timestamp\":\"2026-12-07T18:00:00Z\","
                + "\"transactions\":["
                + transactionJson(uuid, productId, quantity, unitPrice, reportedTotal)
                + "]}";
    }

    private SyncBatchRequest singleSaleRequest(UUID uuid, long productId, String total) {
        return new SyncBatchRequest(
                "POS-TEST",
                Instant.parse("2026-12-07T18:00:00Z"),
                List.of(new SyncTransactionRequest(
                        uuid,
                        Instant.parse("2026-12-07T17:59:00Z"),
                        new BigDecimal(total),
                        BigDecimal.ZERO,
                        PaymentMethod.CASH,
                        List.of(new SyncLineItemRequest(
                                productId, 1, new BigDecimal("10.00"), BigDecimal.ZERO)))));
    }

    private String transactionJson(
            UUID uuid, long productId, int quantity, String unitPrice, String reportedTotal) {
        return "{"
                + "\"uuid\":\"" + uuid + "\","
                + "\"client_created_at\":\"2026-12-07T17:59:00Z\","
                + "\"reported_total_amount\":" + reportedTotal + ","
                + "\"global_discount_amount\":0.00,"
                + "\"payment_method\":\"CASH\","
                + "\"line_items\":[{"
                + "\"product_id\":" + productId + ","
                + "\"quantity\":" + quantity + ","
                + "\"unit_price\":" + unitPrice + ","
                + "\"discount_amount\":0.00"
                + "}]}";
    }

    private String login(String username, String password) throws Exception {
        MvcResult result = mockMvc.perform(post("/api/v1/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"username\":\"" + username + "\",\"password\":\"" + password + "\"}"))
                .andExpect(status().isOk())
                .andReturn();
        JsonNode body = objectMapper.readTree(result.getResponse().getContentAsString());
        return body.get("access_token").asText();
    }

    private String bearer(String token) {
        return "Bearer " + token;
    }

    private String ean13(String base12) {
        int sum = 0;
        for (int index = 0; index < 12; index++) {
            int digit = base12.charAt(index) - '0';
            sum += (index % 2 == 0) ? digit : digit * 3;
        }
        int check = (10 - (sum % 10)) % 10;
        return base12 + check;
    }
}
