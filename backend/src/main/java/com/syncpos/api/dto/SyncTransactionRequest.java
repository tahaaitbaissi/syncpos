package com.syncpos.api.dto;

import com.syncpos.domain.enums.PaymentMethod;
import jakarta.validation.Valid;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

/**
 * One offline sale in a sync batch.
 */
public record SyncTransactionRequest(
        @NotNull UUID uuid,
        @NotNull Instant clientCreatedAt,
        @NotNull @DecimalMin("0.00") BigDecimal reportedTotalAmount,
        @DecimalMin("0.00") BigDecimal globalDiscountAmount,
        @NotNull PaymentMethod paymentMethod,
        @NotEmpty List<@Valid SyncLineItemRequest> lineItems) {
}
