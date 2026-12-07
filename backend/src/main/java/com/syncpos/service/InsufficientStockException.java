package com.syncpos.service;

import org.springframework.http.HttpStatus;

/**
 * A stock operation would go below zero.
 */
public class InsufficientStockException extends ApiException {

    /**
     * Creates the exception.
     *
     * @param message safe message
     */
    public InsufficientStockException(String message) {
        super(HttpStatus.UNPROCESSABLE_ENTITY, "INSUFFICIENT_STOCK", message);
    }
}
