package com.syncpos.service;

import org.springframework.http.HttpStatus;

/**
 * A sync line item is malformed or inconsistent.
 */
public class InvalidLineItemException extends ApiException {

    /**
     * Creates the exception.
     *
     * @param message safe message
     */
    public InvalidLineItemException(String message) {
        super(HttpStatus.UNPROCESSABLE_ENTITY, "INVALID_LINE_ITEM", message);
    }
}
