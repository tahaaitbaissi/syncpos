package com.syncpos.api.error;

import java.time.Instant;
import java.util.List;

/**
 * Normalized error body shared by the API and the security layer.
 */
public record ErrorResponse(
        Instant timestamp,
        int status,
        String errorCode,
        String message,
        String path,
        List<FieldErrorResponse> fieldErrors,
        Object details) {

    /**
     * Creates a minimal error response.
     *
     * @param status HTTP status
     * @param errorCode stable error code
     * @param message safe message
     * @param path request path
     * @return error response
     */
    public static ErrorResponse of(int status, String errorCode, String message, String path) {
        return new ErrorResponse(Instant.now(), status, errorCode, message, path, null, null);
    }
}
