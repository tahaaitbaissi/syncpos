package com.syncpos.api.dto;

import java.math.BigDecimal;
import java.time.Instant;

/**
 * One stock row.
 */
public record StockReportRow(
        Long productId,
        String name,
        String category,
        int stockQuantity,
        BigDecimal price,
        boolean active,
        Instant updatedAt) {
}
