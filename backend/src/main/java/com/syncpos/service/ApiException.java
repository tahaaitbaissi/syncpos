package com.syncpos.service;

import org.springframework.http.HttpStatus;

/**
 * Base class for API-visible business exceptions.
 */
public class ApiException extends RuntimeException {

    private final HttpStatus status;
    private final String errorCode;
    private final Object details;

    /**
     * Creates the exception.
     *
     * @param status HTTP status
     * @param errorCode stable code
     * @param message safe message
     */
    public ApiException(HttpStatus status, String errorCode, String message) {
        this(status, errorCode, message, null);
    }

    /**
     * Creates the exception with details.
     *
     * @param status HTTP status
     * @param errorCode stable code
     * @param message safe message
     * @param details optional details
     */
    public ApiException(HttpStatus status, String errorCode, String message, Object details) {
        super(message);
        this.status = status;
        this.errorCode = errorCode;
        this.details = details;
    }

    public HttpStatus getStatus() {
        return status;
    }

    public String getErrorCode() {
        return errorCode;
    }

    public Object getDetails() {
        return details;
    }
}
