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
 * Report endpoint RBAC and empty-range contract.
 */
@SpringBootTest(properties = {"spring.flyway.enabled=true"})
@AutoConfigureMockMvc
@ActiveProfiles("test")
class ReportControllerIntegrationTest extends AbstractIntegrationTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    @Test
    void managerCanReadSalesAndStockReports() throws Exception {
        String manager = login("manager", "Password123!");

        mockMvc.perform(get("/api/v1/reports/sales")
                        .param("from", "2035-01-01")
                        .param("to", "2035-01-02")
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.totals.transaction_count").value(0))
                .andExpect(jsonPath("$.rows").isEmpty());

        mockMvc.perform(get("/api/v1/reports/stock")
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items").isArray());
    }

    @Test
    void cashierCannotReadReports() throws Exception {
        String cashier = login("cashier", "Password123!");

        mockMvc.perform(get("/api/v1/reports/sales")
                        .param("from", "2035-01-01")
                        .param("to", "2035-01-02")
                        .header(HttpHeaders.AUTHORIZATION, bearer(cashier)))
                .andExpect(status().isForbidden());
    }

    @Test
    void invalidDateRangeIs400() throws Exception {
        String manager = login("manager", "Password123!");

        mockMvc.perform(get("/api/v1/reports/sales")
                        .param("from", "2035-01-02")
                        .param("to", "2035-01-01")
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.error_code").value("VALIDATION_ERROR"));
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
