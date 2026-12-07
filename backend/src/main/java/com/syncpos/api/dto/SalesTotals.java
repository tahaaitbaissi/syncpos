package com.syncpos.api.dto;

import java.math.BigDecimal;

/**
 * Sales totals for a report.
 */
public record SalesTotals(
        BigDecimal grossSales,
        BigDecimal discounts,
        BigDecimal netSales,
        long transactionCount) {
}
