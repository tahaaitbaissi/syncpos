package com.syncpos.api.dto;

import java.math.BigDecimal;
import java.util.UUID;

/**
 * Outcome of one transaction in a sync batch.
 */
public record SyncItemResult(
        UUID uuid,
        String status,
        UUID transactionUuid,
        BigDecimal totalAmount,
        String errorCode,
        String message,
        boolean retryable) {

    /**
     * Creates an accepted result.
     *
     * @param uuid transaction UUID
     * @param total authoritative total
     * @return result
     */
    public static SyncItemResult accepted(UUID uuid, BigDecimal total) {
        return new SyncItemResult(uuid, "ACCEPTED", uuid, total, null, null, false);
    }

    /**
     * Creates a duplicate result.
     *
     * @param uuid transaction UUID
     * @param total stored total
     * @return result
     */
    public static SyncItemResult duplicate(UUID uuid, BigDecimal total) {
        return new SyncItemResult(uuid, "DUPLICATE", uuid, total, null, null, false);
    }

    /**
     * Creates a rejected result.
     *
     * @param uuid transaction UUID
     * @param code stable error code
     * @param message safe message
     * @return result
     */
    public static SyncItemResult rejected(UUID uuid, String code, String message) {
        return new SyncItemResult(uuid, "REJECTED", null, null, code, message, false);
    }

    /**
     * Creates a retryable result.
     *
     * @param uuid transaction UUID
     * @param code stable error code
     * @param message safe message
     * @return result
     */
    public static SyncItemResult retry(UUID uuid, String code, String message) {
        return new SyncItemResult(uuid, "RETRY", null, null, code, message, true);
    }
}
