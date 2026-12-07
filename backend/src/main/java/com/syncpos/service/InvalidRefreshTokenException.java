package com.syncpos.service;

/**
 * Raised when a refresh token is missing, expired, revoked or replayed.
 */
public class InvalidRefreshTokenException extends RuntimeException {

    /**
     * Creates the exception.
     *
     * @param message safe message
     */
    public InvalidRefreshTokenException(String message) {
        super(message);
    }
}
