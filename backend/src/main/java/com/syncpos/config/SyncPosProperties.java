package com.syncpos.config;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

import java.time.Duration;

/**
 * Externalized SyncPOS configuration.
 */
@ConfigurationProperties(prefix = "syncpos")
@Validated
public class SyncPosProperties {

    @Valid
    private final Jwt jwt = new Jwt();

    @Valid
    private final Auth auth = new Auth();

    @Valid
    private final Sync sync = new Sync();

    public Jwt getJwt() {
        return jwt;
    }

    public Auth getAuth() {
        return auth;
    }

    public Sync getSync() {
        return sync;
    }

    /**
     * JWT and refresh-token configuration.
     */
    public static class Jwt {

        @NotBlank
        @Size(min = 32, message = "JWT secret must be at least 32 characters")
        private String secret;

        @NotNull
        private Duration accessTtl = Duration.ofMinutes(15);

        @NotNull
        private Duration refreshTtl = Duration.ofDays(7);

        public String getSecret() {
            return secret;
        }

        public void setSecret(String secret) {
            this.secret = secret;
        }

        public Duration getAccessTtl() {
            return accessTtl;
        }

        public void setAccessTtl(Duration accessTtl) {
            this.accessTtl = accessTtl;
        }

        public Duration getRefreshTtl() {
            return refreshTtl;
        }

        public void setRefreshTtl(Duration refreshTtl) {
            this.refreshTtl = refreshTtl;
        }
    }

    /**
     * Authentication cookie configuration.
     */
    public static class Auth {

        private boolean cookieSecure = true;

        public boolean isCookieSecure() {
            return cookieSecure;
        }

        public void setCookieSecure(boolean cookieSecure) {
            this.cookieSecure = cookieSecure;
        }
    }

    /**
     * Sync endpoint limits.
     */
    public static class Sync {

        @Min(1)
        private int maxBatchSize = 100;

        public int getMaxBatchSize() {
            return maxBatchSize;
        }

        public void setMaxBatchSize(int maxBatchSize) {
            this.maxBatchSize = maxBatchSize;
        }
    }
}
