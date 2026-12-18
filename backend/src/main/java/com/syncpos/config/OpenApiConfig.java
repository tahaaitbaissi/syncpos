package com.syncpos.config;

import io.swagger.v3.oas.models.Components;
import io.swagger.v3.oas.models.OpenAPI;
import io.swagger.v3.oas.models.info.Info;
import io.swagger.v3.oas.models.security.SecurityRequirement;
import io.swagger.v3.oas.models.security.SecurityScheme;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * OpenAPI metadata and bearer JWT security for the SyncPOS API.
 */
@Configuration(proxyBeanMethods = false)
public class OpenApiConfig {

    /** Name of the bearer JWT security scheme. */
    public static final String BEARER_AUTH = "bearerAuth";

    /**
     * Creates the OpenAPI definition served at {@code /v3/api-docs}.
     *
     * @return OpenAPI metadata with a global bearer JWT requirement
     */
    @Bean
    public OpenAPI syncPosOpenApi() {
        SecurityScheme bearerScheme = new SecurityScheme()
                .name(BEARER_AUTH)
                .type(SecurityScheme.Type.HTTP)
                .scheme("bearer")
                .bearerFormat("JWT")
                .description("JWT access token obtained from POST /api/v1/auth/login");
        return new OpenAPI()
                .info(new Info()
                        .title("SyncPOS API")
                        .version("1.0.0")
                        .description("""
                                Offline-first point-of-sale API: JWT authentication, catalogue, \
                                stock ledger, idempotent batch sync of offline sales, and manager reports. \
                                Errors are returned in a normalized envelope (timestamp, status, \
                                error_code, message, path, field_errors, details)."""))
                .components(new Components().addSecuritySchemes(BEARER_AUTH, bearerScheme))
                .addSecurityItem(new SecurityRequirement().addList(BEARER_AUTH));
    }
}
