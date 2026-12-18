package com.syncpos;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.syncpos.domain.entity.Category;
import com.syncpos.domain.entity.Product;
import com.syncpos.repository.CategoryRepository;
import com.syncpos.repository.ProductRepository;
import jakarta.persistence.EntityManagerFactory;
import jakarta.servlet.http.Cookie;
import org.hibernate.SessionFactory;
import org.hibernate.stat.Statistics;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfSystemProperty;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Repeatable performance verification against real PostgreSQL (Testcontainers).
 */
@SpringBootTest(properties = {
        "spring.flyway.enabled=true",
        "spring.jpa.properties.hibernate.generate_statistics=true"
})
@AutoConfigureMockMvc
@ActiveProfiles("test")
class PerformanceVerificationIntegrationTest extends AbstractIntegrationTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private CategoryRepository categoryRepository;

    @Autowired
    private ProductRepository productRepository;

    @Autowired
    private EntityManagerFactory entityManagerFactory;

    @Test
    void measureSyncBatchReplayReportsCatalogueAndAuthPerformance() throws Exception {
        runPerformanceSuite(false);
    }

    @Test
    @EnabledIfSystemProperty(named = "perf.enforce", matches = "true")
    void enforceOfficialBackendLatencyTargets() throws Exception {
        runPerformanceSuite(true);
    }

    private void runPerformanceSuite(boolean enforceWallClock) throws Exception {
        // Seed 50 active products with ample stock so 100+ sync batches never hit stock exhaustion.
        Category cat = categoryRepository.findById(1L).orElseThrow();
        List<Product> perfProducts = new ArrayList<>();
        for (int i = 0; i < 50; i++) {
            Product p = new Product();
            p.setCategory(cat);
            p.setName("Perf Product " + i);
            p.setBarcode("990000000" + String.format("%04d", i));
            p.setPrice(new BigDecimal("10.00"));
            p.setStockQuantity(10_000);
            p.setActive(true);
            perfProducts.add(productRepository.save(p));
        }

        // 1. Measure login & refresh
        long loginStart = System.nanoTime();
        MvcResult loginRes = mockMvc.perform(post("/api/v1/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"username\":\"cashier\",\"password\":\"Password123!\"}"))
                .andExpect(status().isOk())
                .andReturn();
        double loginMs = (System.nanoTime() - loginStart) / 1_000_000.0;
        String cashierToken = objectMapper.readTree(loginRes.getResponse().getContentAsString())
                .get("access_token").asText();
        Cookie refreshCookie = loginRes.getResponse().getCookie("refresh_token");
        assertThat(refreshCookie).isNotNull();

        long refreshStart = System.nanoTime();
        mockMvc.perform(post("/api/v1/auth/refresh").cookie(refreshCookie))
                .andExpect(status().isOk());
        double refreshMs = (System.nanoTime() - refreshStart) / 1_000_000.0;

        MvcResult mgrRes = mockMvc.perform(post("/api/v1/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"username\":\"manager\",\"password\":\"Password123!\"}"))
                .andExpect(status().isOk())
                .andReturn();
        String managerToken = objectMapper.readTree(mgrRes.getResponse().getContentAsString())
                .get("access_token").asText();

        // Warm up JVM / Hibernate / Hikari with full-sized batches so the measured
        // run reflects steady-state performance instead of first-run JIT and pool warmup.
        for (int warmup = 0; warmup < 2; warmup++) {
            String warmupPayload = buildBatchPayload(perfProducts, 100);
            mockMvc.perform(post("/api/v1/sync/transactions")
                            .header(HttpHeaders.AUTHORIZATION, "Bearer " + cashierToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(warmupPayload))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.summary.accepted").value(100));
        }

        // 2. Measure 100-transaction batch server processing (Issue #5 target: < 2000 ms)
        String batch100Payload = buildBatchPayload(perfProducts, 100);
        Statistics stats = entityManagerFactory.unwrap(SessionFactory.class).getStatistics();
        stats.clear();
        long syncStart = System.nanoTime();
        mockMvc.perform(post("/api/v1/sync/transactions")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + cashierToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(batch100Payload))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.summary.accepted").value(100))
                .andExpect(jsonPath("$.summary.rejected").value(0));
        double sync100Ms = (System.nanoTime() - syncStart) / 1_000_000.0;
        long syncStatements = stats.getPrepareStatementCount();

        // 3. Measure 100-transaction duplicate replay
        stats.clear();
        long replayStart = System.nanoTime();
        mockMvc.perform(post("/api/v1/sync/transactions")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + cashierToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(batch100Payload))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.summary.duplicate").value(100));
        double replay100Ms = (System.nanoTime() - replayStart) / 1_000_000.0;
        long replayStatements = stats.getPrepareStatementCount();

        // 4. Measure paged catalogue GET
        stats.clear();
        long catStart = System.nanoTime();
        mockMvc.perform(get("/api/v1/products?size=50")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + cashierToken))
                .andExpect(status().isOk());
        double productsMs = (System.nanoTime() - catStart) / 1_000_000.0;
        long productsStatements = stats.getPrepareStatementCount();

        // 5. Measure sales & stock reports over 105+ transactions
        String today = LocalDate.now().toString();
        stats.clear();
        long reportStart = System.nanoTime();
        MvcResult salesReport = mockMvc.perform(get("/api/v1/reports/sales?from=" + today + "&to=" + today + "&group_by=product")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + managerToken))
                .andExpect(status().isOk())
                .andReturn();
        double salesReportMs = (System.nanoTime() - reportStart) / 1_000_000.0;
        long salesReportStatements = stats.getPrepareStatementCount();
        JsonNode salesNode = objectMapper.readTree(salesReport.getResponse().getContentAsString());
        assertThat(salesNode.get("totals").get("transaction_count").asInt()).isGreaterThanOrEqualTo(105);

        stats.clear();
        long stockStart = System.nanoTime();
        mockMvc.perform(get("/api/v1/reports/stock")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + managerToken))
                .andExpect(status().isOk());
        double stockReportMs = (System.nanoTime() - stockStart) / 1_000_000.0;
        long stockReportStatements = stats.getPrepareStatementCount();

        System.out.printf(
                "PERF_BACKEND loginMs=%.2f refreshMs=%.2f sync100Ms=%.2f sync100TxPerSec=%.1f syncStmts=%d replay100Ms=%.2f replayStmts=%d productsMs=%.2f productsStmts=%d salesReportMs=%.2f salesReportStmts=%d stockReportMs=%.2f stockReportStmts=%d%n",
                loginMs, refreshMs, sync100Ms, 100_000.0 / sync100Ms, syncStatements,
                replay100Ms, replayStatements, productsMs, productsStatements,
                salesReportMs, salesReportStatements, stockReportMs, stockReportStatements);

        assertThat(syncStatements).isLessThanOrEqualTo(905L);
        assertThat(replayStatements).isLessThanOrEqualTo(205L);
        assertThat(salesReportStatements).isLessThanOrEqualTo(2L);
        assertThat(stockReportStatements).isLessThanOrEqualTo(1L);
        if (enforceWallClock) {
            assertThat(sync100Ms).isLessThan(2000.0);
            assertThat(replay100Ms).isLessThan(2000.0);
        }
    }

    private String buildBatchPayload(List<Product> products, int count) throws Exception {
        List<Map<String, Object>> transactions = new ArrayList<>();
        String now = Instant.now().toString();
        for (int i = 0; i < count; i++) {
            Product p1 = products.get(i % products.size());
            Product p2 = products.get((i + 1) % products.size());
            Map<String, Object> tx = new LinkedHashMap<>();
            tx.put("uuid", UUID.randomUUID().toString());
            tx.put("client_created_at", now);
            tx.put("reported_total_amount", 20.00);
            tx.put("global_discount_amount", 0.00);
            tx.put("payment_method", "CASH");
            tx.put("line_items", List.of(
                    Map.of("product_id", p1.getId(), "quantity", 1, "unit_price", 10.00, "discount_amount", 0.00),
                    Map.of("product_id", p2.getId(), "quantity", 1, "unit_price", 10.00, "discount_amount", 0.00)));
            transactions.add(tx);
        }
        return objectMapper.writeValueAsString(Map.of(
                "device_id", "POS-PERF-01",
                "sync_timestamp", now,
                "transactions", transactions));
    }
}

