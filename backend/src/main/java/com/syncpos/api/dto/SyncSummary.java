package com.syncpos.api.dto;

/**
 * Batch result summary.
 */
public record SyncSummary(int accepted, int duplicate, int rejected, int retry) {
}
