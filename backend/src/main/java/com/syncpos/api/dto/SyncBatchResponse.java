package com.syncpos.api.dto;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

/**
 * Batch sync response.
 */
public record SyncBatchResponse(
        UUID batchId,
        Instant receivedAt,
        SyncSummary summary,
        List<SyncItemResult> results) {
}
