package com.syncpos.api.dto;

import java.math.BigDecimal;
import java.time.Instant;

/**
 * Product response.
 */
public record ProductResponse(
        Long id,
        Long categoryId,
        String name,
        String barcode,
        BigDecimal price,
        int stockQuantity,
        boolean active,
        Instant updatedAt) {
}
