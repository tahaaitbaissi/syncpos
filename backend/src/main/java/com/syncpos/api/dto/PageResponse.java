package com.syncpos.api.dto;

import java.util.List;

/**
 * Simple pagination envelope.
 */
public record PageResponse<T>(List<T> items, int page, int size, long total) {
}
