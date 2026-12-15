package com.syncpos;

import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import java.util.Arrays;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Verifies that explicit `dev` profile activation includes classpath:db/seed and loads demo data.
 */
@Testcontainers
@ActiveProfiles("dev")
@SpringBootTest(properties = {
        "syncpos.jwt.secret=dev-profile-test-secret-at-least-32-chars",
        "syncpos.auth.cookie-secure=false"
})
class DevProfileFlywaySeedIntegrationTest {

    @Container
    @ServiceConnection
    static final PostgreSQLContainer<?> POSTGRES =
            new PostgreSQLContainer<>("postgres:16-alpine");

    @Autowired
    private JdbcTemplate jdbcTemplate;

    @Autowired
    private Flyway flyway;

    @Test
    void explicitDevProfileIncludesSeedLocationAndSeedsDemoData() {
        assertThat(Arrays.stream(flyway.getConfiguration().getLocations())
                .map(Object::toString))
                .containsExactly("classpath:db/migration", "classpath:db/seed");

        assertThat(jdbcTemplate.queryForObject(
                "SELECT count(*) FROM syncpos.users WHERE username IN ('manager', 'cashier')",
                Integer.class)).isEqualTo(2);
        assertThat(jdbcTemplate.queryForObject(
                "SELECT count(*) FROM syncpos.categories",
                Integer.class)).isEqualTo(2);
        assertThat(jdbcTemplate.queryForObject(
                "SELECT count(*) FROM syncpos.products",
                Integer.class)).isEqualTo(4);
    }
}

