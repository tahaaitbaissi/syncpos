package com.syncpos.service;

import org.springframework.http.HttpStatus;

/**
 * The sync request exceeds the configured transaction cap.
 */
public class SyncBatchTooLargeException extends ApiException {

    /**
     * Creates the exception.
     *
     * @param message safe message
     */
    public SyncBatchTooLargeException(String message) {
        super(HttpStatus.BAD_REQUEST, "SYNC_BATCH_TOO_LARGE", message);
    }
}
