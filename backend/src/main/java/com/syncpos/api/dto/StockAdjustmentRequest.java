package com.syncpos.api.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/**
 * Stock adjustment payload. Exactly one of `delta` or `countedQuantity` must be supplied.
 */
public record StockAdjustmentRequest(
        Integer delta,
        Integer countedQuantity,
        @NotBlank @Size(max = 255) String reason) {
}
