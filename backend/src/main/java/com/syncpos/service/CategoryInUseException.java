package com.syncpos.service;

import org.springframework.http.HttpStatus;

/**
 * A category still has active products.
 */
public class CategoryInUseException extends ApiException {

    /**
     * Creates the exception.
     *
     * @param message safe message
     */
    public CategoryInUseException(String message) {
        super(HttpStatus.CONFLICT, "CATEGORY_IN_USE", message);
    }
}
