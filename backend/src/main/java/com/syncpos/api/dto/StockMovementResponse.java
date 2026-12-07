package com.syncpos.api.dto;

import java.time.Instant;
import java.util.UUID;

/**
 * One stock ledger entry.
 */
public record StockMovementResponse(
        Long id,
        String movementType,
        int quantityDelta,
        String reason,
        UUID referenceUuid,
        Long createdBy,
        Instant createdAt) {
}
