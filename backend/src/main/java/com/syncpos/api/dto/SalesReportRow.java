package com.syncpos.api.dto;

import java.math.BigDecimal;

/**
 * One grouped sales row.
 */
public record SalesReportRow(
        String key,
        BigDecimal grossSales,
        BigDecimal discounts,
        BigDecimal netSales,
        long transactionCount) {
}
