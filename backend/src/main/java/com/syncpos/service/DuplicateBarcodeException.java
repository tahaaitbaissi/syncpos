package com.syncpos.service;

import org.springframework.http.HttpStatus;

/**
 * A product barcode already exists.
 */
public class DuplicateBarcodeException extends ApiException {

    /**
     * Creates the exception.
     *
     * @param message safe message
     */
    public DuplicateBarcodeException(String message) {
        super(HttpStatus.CONFLICT, "DUPLICATE_BARCODE", message);
    }
}
