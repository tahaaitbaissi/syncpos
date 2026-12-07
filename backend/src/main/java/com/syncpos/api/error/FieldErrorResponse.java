package com.syncpos.api.error;

/**
 * One field-level validation error.
 */
public record FieldErrorResponse(String field, String message) {
}
