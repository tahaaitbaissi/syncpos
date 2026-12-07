package com.syncpos.api.dto;

import java.time.LocalDate;
import java.util.List;

/**
 * Sales report response.
 */
public record SalesReportResponse(
        LocalDate from,
        LocalDate to,
        String groupBy,
        SalesTotals totals,
        List<SalesReportRow> rows) {
}
