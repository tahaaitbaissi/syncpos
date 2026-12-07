package com.syncpos.domain.enums;

/**
 * How the customer paid. The MVP records the method; it does not charge online.
 */
public enum PaymentMethod {
    CASH,
    CARD,
    OTHER
}
