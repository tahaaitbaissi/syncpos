package com.syncpos.api.dto;

import java.time.Instant;

/**
 * Current stock for a product.
 */
public record StockResponse(Long productId, int stockQuantity, Instant updatedAt) {
}
