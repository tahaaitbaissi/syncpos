package com.syncpos.api.dto;

import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;

import java.math.BigDecimal;

/**
 * One sale line in a sync batch.
 */
public record SyncLineItemRequest(
        @NotNull Long productId,
        @Min(1) int quantity,
        @NotNull @DecimalMin("0.00") BigDecimal unitPrice,
        @DecimalMin("0.00") BigDecimal discountAmount) {
}
