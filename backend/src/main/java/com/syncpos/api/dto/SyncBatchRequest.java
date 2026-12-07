package com.syncpos.api.dto;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

import java.time.Instant;
import java.util.List;

/**
 * Batch sync envelope. The JWT identifies the cashier; the payload never carries a cashier id.
 */
public record SyncBatchRequest(
        @NotBlank @Size(max = 100) String deviceId,
        @NotNull Instant syncTimestamp,
        @NotEmpty List<@Valid SyncTransactionRequest> transactions) {
}
