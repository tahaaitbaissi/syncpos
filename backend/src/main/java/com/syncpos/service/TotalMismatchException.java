package com.syncpos.service;

import org.springframework.http.HttpStatus;

/**
 * The reported sale total does not match the server-recomputed total.
 */
public class TotalMismatchException extends ApiException {

    /**
     * Creates the exception.
     *
     * @param message safe message
     */
    public TotalMismatchException(String message) {
        super(HttpStatus.UNPROCESSABLE_ENTITY, "TOTAL_MISMATCH", message);
    }
}
