package com.syncpos.api.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/**
 * Category create/update payload.
 */
public record CategoryRequest(
        @NotBlank @Size(max = 100) String name,
        @Size(max = 255) String description) {
}
