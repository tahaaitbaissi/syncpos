package com.syncpos;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Stock adjustment, ledger and RBAC.
 */
@SpringBootTest(properties = {"spring.flyway.enabled=true"})
@AutoConfigureMockMvc
@ActiveProfiles("test")
class StockControllerIntegrationTest extends AbstractIntegrationTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    @Test
    void managerCanAdjustStockAndReadLedger() throws Exception {
        String manager = login("manager", "Password123!");
        long productId = createProduct(manager, "1234567890166", 10);

        mockMvc.perform(post("/api/v1/products/" + productId + "/stock-adjustments")
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"delta\":-3,\"reason\":\"Casse constatée\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.stock_quantity").value(7));

        mockMvc.perform(post("/api/v1/products/" + productId + "/stock-adjustments")
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"delta\":5,\"reason\":\"Réception\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.stock_quantity").value(12));

        mockMvc.perform(post("/api/v1/products/" + productId + "/stock-adjustments")
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"counted_quantity\":4,\"reason\":\"Inventaire\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.stock_quantity").value(4));

        mockMvc.perform(get("/api/v1/products/" + productId + "/stock-movements")
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.total").value(3))
                .andExpect(jsonPath("$.items[0].quantity_delta").value(-8))
                .andExpect(jsonPath("$.items[0].created_by").value(1));
    }

    @Test
    void insufficientStockReturns422AndKeepsStock() throws Exception {
        String manager = login("manager", "Password123!");
        long productId = createProduct(manager, "1234567890173", 2);

        mockMvc.perform(post("/api/v1/products/" + productId + "/stock-adjustments")
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"delta\":-100,\"reason\":\"Test\"}"))
                .andExpect(status().isUnprocessableEntity())
                .andExpect(jsonPath("$.error_code").value("INSUFFICIENT_STOCK"));

        mockMvc.perform(get("/api/v1/products/" + productId + "/stock")
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.stock_quantity").value(2));
    }

    @Test
    void cashierCannotAdjustStockOrReadLedger() throws Exception {
        String manager = login("manager", "Password123!");
        String cashier = login("cashier", "Password123!");
        long productId = createProduct(manager, "1234567890180", 5);

        mockMvc.perform(post("/api/v1/products/" + productId + "/stock-adjustments")
                        .header(HttpHeaders.AUTHORIZATION, bearer(cashier))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"delta\":-1,\"reason\":\"Interdit\"}"))
                .andExpect(status().isForbidden());

        mockMvc.perform(get("/api/v1/products/" + productId + "/stock-movements")
                        .header(HttpHeaders.AUTHORIZATION, bearer(cashier)))
                .andExpect(status().isForbidden());
    }

    private long createProduct(String token, String barcode, int stock) throws Exception {
        MvcResult result = mockMvc.perform(post("/api/v1/products")
                        .header(HttpHeaders.AUTHORIZATION, bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{"
                                + "\"category_id\":1,"
                                + "\"name\":\"Produit stock " + barcode + "\","
                                + "\"barcode\":\"" + barcode + "\","
                                + "\"price\":10.00,"
                                + "\"stock_quantity\":" + stock
                                + "}"))
                .andExpect(status().isCreated())
                .andReturn();
        return objectMapper.readTree(result.getResponse().getContentAsString()).get("id").asLong();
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
}
