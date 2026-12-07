package com.syncpos.service;

/**
 * Raised when a login or token refresh cannot be authenticated.
 */
public class InvalidCredentialsException extends RuntimeException {

    /**
     * Creates the exception.
     *
     * @param message safe message
     */
    public InvalidCredentialsException(String message) {
        super(message);
    }
}
