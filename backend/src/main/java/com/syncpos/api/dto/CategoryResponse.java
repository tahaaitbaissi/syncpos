package com.syncpos.api.dto;

import java.time.Instant;

/**
 * Category response.
 */
public record CategoryResponse(
        Long id,
        String name,
        String description,
        boolean active,
        Instant createdAt) {
}
