package com.syncpos.api.dto;

import java.time.Instant;
import java.util.List;

/**
 * Stock report response.
 */
public record StockReportResponse(List<StockReportRow> items, Instant generatedAt) {
}
