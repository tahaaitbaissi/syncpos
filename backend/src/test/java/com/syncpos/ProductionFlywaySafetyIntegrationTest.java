package com.syncpos;

import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.core.env.Environment;
import org.springframework.jdbc.core.JdbcTemplate;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Verifies that default (production) configuration and docker-compose.yml never activate db/seed.
 */
@Testcontainers
@SpringBootTest(properties = {
        "syncpos.jwt.secret=prod-safety-test-secret-at-least-32-chars",
        "syncpos.auth.cookie-secure=true"
})
class ProductionFlywaySafetyIntegrationTest {

    @Container
    @ServiceConnection
    static final PostgreSQLContainer<?> POSTGRES =
            new PostgreSQLContainer<>("postgres:16-alpine");

    @Autowired
    private JdbcTemplate jdbcTemplate;

    @Autowired
    private Flyway flyway;

    @Autowired
    private Environment environment;

    @Test
    void defaultProfileDoesNotIncludeSeedLocationOrSeedDemoData() {
        assertThat(environment.getActiveProfiles()).doesNotContain("dev");
        assertThat(Arrays.stream(flyway.getConfiguration().getLocations())
                .map(Object::toString))
                .containsExactly("classpath:db/migration")
                .noneMatch(loc -> loc.contains("db/seed"));

        assertThat(jdbcTemplate.queryForObject(
                "SELECT count(*) FROM syncpos.users WHERE username IN ('manager', 'cashier')",
                Integer.class)).isZero();
        assertThat(jdbcTemplate.queryForObject(
                "SELECT count(*) FROM syncpos.categories",
                Integer.class)).isZero();
        assertThat(jdbcTemplate.queryForObject(
                "SELECT count(*) FROM syncpos.products",
                Integer.class)).isZero();
    }

    @Test
    void dockerComposeDoesNotDefaultToDevProfile() throws Exception {
        Path composePath = Path.of("..", "docker-compose.yml").normalize();
        String compose = Files.readString(composePath);
        assertThat(compose)
                .doesNotContain(":-dev")
                .doesNotContain("SPRING_PROFILES_ACTIVE: dev");

        Path devOverridePath = Path.of("..", "docker-compose.dev.yml").normalize();
        String devOverride = Files.readString(devOverridePath);
        assertThat(devOverride).contains("SPRING_PROFILES_ACTIVE: dev");
    }
}
