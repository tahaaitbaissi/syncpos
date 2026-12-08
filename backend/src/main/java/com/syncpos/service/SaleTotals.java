package com.syncpos.service;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.List;

/**
 * Shared money arithmetic used by the sync processor and the shared test vectors.
 */
public final class SaleTotals {

    private SaleTotals() {
    }

    /**
     * Computes a line total: quantity × unit price − discount, rounded half-up to cents.
     *
     * @param unitPrice unit price
     * @param quantity positive quantity
     * @param discount non-negative line discount
     * @return line total
     */
    public static BigDecimal lineTotal(BigDecimal unitPrice, int quantity, BigDecimal discount) {
        BigDecimal gross = unitPrice
                .multiply(BigDecimal.valueOf(quantity))
                .setScale(2, RoundingMode.HALF_UP);
        return gross.subtract(discount).setScale(2, RoundingMode.HALF_UP);
    }

    /**
     * Computes a transaction total from line totals minus the global discount.
     *
     * @param lineTotals line totals
     * @param globalDiscount transaction-level discount
     * @return transaction total
     */
    public static BigDecimal transactionTotal(
            List<BigDecimal> lineTotals, BigDecimal globalDiscount) {
        BigDecimal total = lineTotals.stream().reduce(BigDecimal.ZERO, BigDecimal::add);
        return total.subtract(globalDiscount).setScale(2, RoundingMode.HALF_UP);
    }
}
