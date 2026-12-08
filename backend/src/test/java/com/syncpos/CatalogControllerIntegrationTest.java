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

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Category/product CRUD and RBAC.
 */
@SpringBootTest(properties = {"spring.flyway.enabled=true"})
@AutoConfigureMockMvc
@ActiveProfiles("test")
class CatalogControllerIntegrationTest extends AbstractIntegrationTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    @Test
    void managerCanCreateAndCashierCanReadProduct() throws Exception {
        String manager = login("manager", "Password123!");
        String cashier = login("cashier", "Password123!");

        MvcResult created = mockMvc.perform(post("/api/v1/products")
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(productJson("1234567890128", "Produit A", "9.99", 5)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.barcode").value("1234567890128"))
                .andReturn();

        long id = objectMapper.readTree(created.getResponse().getContentAsString())
                .get("id").asLong();

        mockMvc.perform(get("/api/v1/products/" + id)
                        .header(HttpHeaders.AUTHORIZATION, bearer(cashier)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.name").value("Produit A"));

        mockMvc.perform(get("/api/v1/products")
                        .param("q", "1234567890128")
                        .header(HttpHeaders.AUTHORIZATION, bearer(cashier)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items[0].barcode").value("1234567890128"));

        mockMvc.perform(get("/api/v1/products")
                        .header(HttpHeaders.AUTHORIZATION, bearer(cashier)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items").isArray());
    }

    @Test
    void cashierCannotCreateProduct() throws Exception {
        String cashier = login("cashier", "Password123!");

        mockMvc.perform(post("/api/v1/products")
                        .header(HttpHeaders.AUTHORIZATION, bearer(cashier))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(productJson("1234567890135", "Interdit", "1.00", 1)))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.error_code").value("FORBIDDEN"));
    }

    @Test
    void duplicateBarcodeReturns409() throws Exception {
        String manager = login("manager", "Password123!");
        String body = productJson("1234567890135", "Doublon", "1.00", 1);

        mockMvc.perform(post("/api/v1/products")
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isCreated());

        mockMvc.perform(post("/api/v1/products")
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.error_code").value("DUPLICATE_BARCODE"));
    }

    @Test
    void softDeleteHidesProduct() throws Exception {
        String manager = login("manager", "Password123!");
        MvcResult created = mockMvc.perform(post("/api/v1/products")
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(productJson("1234567890142", "À supprimer", "2.00", 2)))
                .andExpect(status().isCreated())
                .andReturn();
        long id = objectMapper.readTree(created.getResponse().getContentAsString())
                .get("id").asLong();

        mockMvc.perform(delete("/api/v1/products/" + id)
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager)))
                .andExpect(status().isNoContent());

        mockMvc.perform(get("/api/v1/products/" + id)
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager)))
                .andExpect(status().isNotFound());
    }

    @Test
    void categoryWithActiveProductsCannotBeDeactivated() throws Exception {
        String manager = login("manager", "Password123!");

        mockMvc.perform(delete("/api/v1/categories/2")
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager)))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.error_code").value("CATEGORY_IN_USE"));
    }

    @Test
    void updatingProductDoesNotChangeStock() throws Exception {
        String manager = login("manager", "Password123!");
        MvcResult created = mockMvc.perform(post("/api/v1/products")
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(productJson("1234567890159", "Stock fixe", "3.00", 5)))
                .andExpect(status().isCreated())
                .andReturn();
        long id = objectMapper.readTree(created.getResponse().getContentAsString())
                .get("id").asLong();

        mockMvc.perform(put("/api/v1/products/" + id)
                        .header(HttpHeaders.AUTHORIZATION, bearer(manager))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(productJson("1234567890159", "Stock fixe modifié", "4.00", 99)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.stock_quantity").value(5))
                .andExpect(jsonPath("$.price").value(4.00));
    }

    @Test
    void cashierCannotListInactiveCategories() throws Exception {
        String cashier = login("cashier", "Password123!");

        mockMvc.perform(get("/api/v1/categories")
                        .param("include_inactive", "true")
                        .header(HttpHeaders.AUTHORIZATION, bearer(cashier)))
                .andExpect(status().isForbidden());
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

    private String productJson(String barcode, String name, String price, int stock) {
        return "{"
                + "\"category_id\":1,"
                + "\"name\":\"" + name + "\","
                + "\"barcode\":\"" + barcode + "\","
                + "\"price\":" + price + ","
                + "\"stock_quantity\":" + stock
                + "}";
    }
}
