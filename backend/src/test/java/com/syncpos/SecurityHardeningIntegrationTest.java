package com.syncpos;

import ch.qos.logback.classic.Logger;
import ch.qos.logback.classic.spi.ILoggingEvent;
import ch.qos.logback.core.read.ListAppender;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.syncpos.config.CorsConfig;
import com.syncpos.security.RequestIdFilter;
import jakarta.servlet.http.Cookie;
import org.junit.jupiter.api.Test;
import org.slf4j.LoggerFactory;
import org.slf4j.MDC;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.availability.AvailabilityChangeEvent;
import org.springframework.boot.availability.ReadinessState;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.ApplicationContext;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.options;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Verifies CORS, X-Request-Id correlation, sensitive-data log hygiene, and
 * health/readiness probes.
 */
@SpringBootTest(properties = { "spring.flyway.enabled=true" })
@AutoConfigureMockMvc
@ActiveProfiles("test")
class SecurityHardeningIntegrationTest extends AbstractIntegrationTest {

        @Autowired
        private MockMvc mockMvc;

        @Autowired
        private ObjectMapper objectMapper;

        @Autowired
        private ApplicationContext applicationContext;

        @Test
        void corsRejectsWildcardAndEmptyOriginsAtStartup() {
                assertThatThrownBy(() -> new CorsConfig("*"))
                                .isInstanceOf(IllegalStateException.class)
                                .hasMessageContaining("Wildcard");
                assertThatThrownBy(() -> new CorsConfig("http://localhost:3000,https://*.example.com"))
                                .isInstanceOf(IllegalStateException.class)
                                .hasMessageContaining("Wildcard");
                assertThatThrownBy(() -> new CorsConfig("   "))
                                .isInstanceOf(IllegalStateException.class);
        }

        @Test
        void corsAllowsConfiguredOriginAndRejectsUnconfiguredOrigin() throws Exception {
                mockMvc.perform(options("/api/v1/auth/login")
                                .header(HttpHeaders.ORIGIN, "http://localhost:8090")
                                .header(HttpHeaders.ACCESS_CONTROL_REQUEST_METHOD, "POST"))
                                .andExpect(status().isOk())
                                .andExpect(header().string(HttpHeaders.ACCESS_CONTROL_ALLOW_ORIGIN,
                                                "http://localhost:8090"))
                                .andExpect(header().string(HttpHeaders.ACCESS_CONTROL_ALLOW_CREDENTIALS, "true"));

                mockMvc.perform(options("/api/v1/auth/login")
                                .header(HttpHeaders.ORIGIN, "https://evil.example.com")
                                .header(HttpHeaders.ACCESS_CONTROL_REQUEST_METHOD, "POST"))
                                .andExpect(status().isForbidden())
                                .andExpect(header().doesNotExist(HttpHeaders.ACCESS_CONTROL_ALLOW_ORIGIN));
        }

        @Test
        void requestIdIsGeneratedValidatedPropagatedAndIsolatedConcurrently() throws Exception {
                // 1. Missing X-Request-Id -> generates UUID (including on 401 security error
                // response).
                MvcResult missing = mockMvc.perform(get("/api/v1/auth/me"))
                                .andExpect(status().isUnauthorized())
                                .andReturn();
                String generated = missing.getResponse().getHeader(RequestIdFilter.HEADER_NAME);
                assertThat(generated).isNotBlank();
                assertThat(UUID.fromString(generated)).isNotNull();

                // 1b. 403 Forbidden security error response also propagates X-Request-Id.
                MvcResult cashierLogin = mockMvc.perform(post("/api/v1/auth/login")
                                .contentType(MediaType.APPLICATION_JSON)
                                .content("{\"username\":\"cashier\",\"password\":\"Password123!\"}"))
                                .andExpect(status().isOk())
                                .andReturn();
                String cashierToken = objectMapper.readTree(cashierLogin.getResponse().getContentAsString())
                                .get("access_token").asText();
                mockMvc.perform(get("/api/v1/reports/sales?from=2026-12-01&to=2026-12-15")
                                .header(HttpHeaders.AUTHORIZATION, "Bearer " + cashierToken)
                                .header(RequestIdFilter.HEADER_NAME, "forbidden-req-403"))
                                .andExpect(status().isForbidden())
                                .andExpect(header().string(RequestIdFilter.HEADER_NAME, "forbidden-req-403"));

                // 2. Valid X-Request-Id -> echoed unchanged.
                mockMvc.perform(get("/actuator/health")
                                .header(RequestIdFilter.HEADER_NAME, "pos-term_01.req-42"))
                                .andExpect(status().isOk())
                                .andExpect(header().string(RequestIdFilter.HEADER_NAME, "pos-term_01.req-42"));

                // 3. Invalid X-Request-Id (spaces/symbols) -> replaced with fresh UUID.
                MvcResult invalid = mockMvc.perform(get("/actuator/health")
                                .header(RequestIdFilter.HEADER_NAME, "bad id with spaces!"))
                                .andExpect(status().isOk())
                                .andReturn();
                String replaced = invalid.getResponse().getHeader(RequestIdFilter.HEADER_NAME);
                assertThat(replaced).doesNotContain("bad", " ");
                assertThat(UUID.fromString(replaced)).isNotNull();

                // 3a. CRLF header-injection attempt -> rejected by StrictHttpFirewall, still
                // returns a clean UUID and no injected header.
                MvcResult crlf = mockMvc.perform(get("/actuator/health")
                                .header(RequestIdFilter.HEADER_NAME, "bad\r\nX-Injected: evil"))
                                .andExpect(status().is5xxServerError())
                                .andReturn();
                String crlfReplaced = crlf.getResponse().getHeader(RequestIdFilter.HEADER_NAME);
                assertThat(crlfReplaced).doesNotContain("\r", "\n", "X-Injected");
                assertThat(crlf.getResponse().getHeader("X-Injected")).isNull();
                assertThat(UUID.fromString(crlfReplaced)).isNotNull();

                // 3b. MDC is cleaned up even when a request fails with 4xx/error.
                mockMvc.perform(post("/api/v1/sync/transactions")
                                .header(HttpHeaders.AUTHORIZATION, "Bearer " + cashierToken)
                                .header(RequestIdFilter.HEADER_NAME, "error-cleanup-req")
                                .contentType(MediaType.APPLICATION_JSON)
                                .content("{invalid-json"))
                                .andExpect(status().isBadRequest())
                                .andExpect(header().string(RequestIdFilter.HEADER_NAME, "error-cleanup-req"));
                assertThat(MDC.get(RequestIdFilter.MDC_KEY)).isNull();

                // 4. Concurrent isolation across 8 parallel requests.
                int threads = 8;
                CountDownLatch start = new CountDownLatch(1);
                ExecutorService executor = Executors.newFixedThreadPool(threads);
                try {
                        List<Future<String>> futures = new ArrayList<>();
                        for (int i = 0; i < threads; i++) {
                                String expectedId = "concurrent-req-" + i;
                                futures.add(executor.submit(() -> {
                                        start.await();
                                        MvcResult res = mockMvc.perform(get("/actuator/health")
                                                        .header(RequestIdFilter.HEADER_NAME, expectedId))
                                                        .andExpect(status().isOk())
                                                        .andReturn();
                                        assertThat(MDC.get(RequestIdFilter.MDC_KEY)).isNull();
                                        return res.getResponse().getHeader(RequestIdFilter.HEADER_NAME);
                                }));
                        }
                        start.countDown();
                        for (int i = 0; i < threads; i++) {
                                assertThat(futures.get(i).get()).isEqualTo("concurrent-req-" + i);
                        }
                } finally {
                        executor.shutdownNow();
                }
                assertThat(MDC.get(RequestIdFilter.MDC_KEY)).isNull();
        }

        @Test
        void sensitiveCredentialsTokensAndCookiesNeverAppearInLogs() throws Exception {
                Logger rootLogger = (Logger) LoggerFactory.getLogger(org.slf4j.Logger.ROOT_LOGGER_NAME);
                ListAppender<ILoggingEvent> appender = new ListAppender<>();
                appender.start();
                rootLogger.addAppender(appender);

                String secretPassword = "Password123!";
                String badPassword = "super-secret-wrong-password";
                String accessToken = null;
                String refreshCookieVal = null;
                try {
                        MvcResult okLogin = mockMvc.perform(post("/api/v1/auth/login")
                                        .header(RequestIdFilter.HEADER_NAME, "log-audit-01")
                                        .contentType(MediaType.APPLICATION_JSON)
                                        .content("{\"username\":\"cashier\",\"password\":\"" + secretPassword + "\"}"))
                                        .andExpect(status().isOk())
                                        .andReturn();
                        JsonNode loginJson = objectMapper.readTree(okLogin.getResponse().getContentAsString());
                        accessToken = loginJson.get("access_token").asText();
                        Cookie refreshCookie = okLogin.getResponse().getCookie("refresh_token");
                        assertThat(refreshCookie).isNotNull();
                        refreshCookieVal = refreshCookie.getValue();

                        // Failed login
                        mockMvc.perform(post("/api/v1/auth/login")
                                        .contentType(MediaType.APPLICATION_JSON)
                                        .content("{\"username\":\"cashier\",\"password\":\"" + badPassword + "\"}"))
                                        .andExpect(status().isUnauthorized());

                        // Refresh rotation
                        MvcResult refreshed = mockMvc.perform(post("/api/v1/auth/refresh")
                                        .cookie(refreshCookie))
                                        .andExpect(status().isOk())
                                        .andReturn();
                        Cookie rotatedCookie = refreshed.getResponse().getCookie("refresh_token");
                        assertThat(rotatedCookie).isNotNull();

                        // Invalid sync payload (triggers validation/error path)
                        mockMvc.perform(post("/api/v1/sync/transactions")
                                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken)
                                        .contentType(MediaType.APPLICATION_JSON)
                                        .content("{\"device_id\":\"POS-LOG\",\"transactions\":[]}"))
                                        .andExpect(status().isBadRequest());

                        // Logout
                        mockMvc.perform(post("/api/v1/auth/logout")
                                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken)
                                        .cookie(rotatedCookie))
                                        .andExpect(status().isNoContent());

                        for (ILoggingEvent event : appender.list) {
                                String msg = event.getFormattedMessage();
                                assertThat(msg)
                                                .doesNotContain(secretPassword)
                                                .doesNotContain(badPassword)
                                                .doesNotContain(accessToken)
                                                .doesNotContain(refreshCookieVal)
                                                .doesNotContain("Bearer ")
                                                .doesNotContain("refresh_token=");
                        }
                } finally {
                        rootLogger.detachAppender(appender);
                        appender.stop();
                }
        }

        @Test
        void healthLivenessAndReadinessReflectApplicationAndAvailabilityState() throws Exception {
                mockMvc.perform(get("/actuator/health"))
                                .andExpect(status().isOk())
                                .andExpect(jsonPath("$.status").value("UP"))
                                .andExpect(jsonPath("$.components").doesNotExist());

                mockMvc.perform(get("/actuator/health/liveness"))
                                .andExpect(status().isOk())
                                .andExpect(jsonPath("$.status").value("UP"));

                mockMvc.perform(get("/actuator/health/readiness"))
                                .andExpect(status().isOk())
                                .andExpect(jsonPath("$.status").value("UP"));

                try {
                        AvailabilityChangeEvent.publish(applicationContext, ReadinessState.REFUSING_TRAFFIC);
                        mockMvc.perform(get("/actuator/health/readiness"))
                                        .andExpect(status().isServiceUnavailable())
                                        .andExpect(jsonPath("$.status").value("OUT_OF_SERVICE"));
                } finally {
                        AvailabilityChangeEvent.publish(applicationContext, ReadinessState.ACCEPTING_TRAFFIC);
                }

                mockMvc.perform(get("/actuator/health/readiness"))
                                .andExpect(status().isOk())
                                .andExpect(jsonPath("$.status").value("UP"));
        }

        @Test
        void openApiDocsEndpointReturnsValidOpenApiSpec() throws Exception {
                mockMvc.perform(get("/v3/api-docs"))
                                .andExpect(status().isOk())
                                .andExpect(jsonPath("$.openapi").isNotEmpty())
                                .andExpect(jsonPath("$.paths['/api/v1/auth/login']").exists());
        }
}
