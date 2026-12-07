package com.syncpos.api.dto;

import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Digits;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

import java.math.BigDecimal;

/**
 * Product create/update payload.
 *
 * <p>`stockQuantity` is used on create; the update path ignores it so stock changes go through the
 * stock-adjustment endpoint.</p>
 */
public record ProductRequest(
        @NotNull Long categoryId,
        @NotBlank @Size(max = 150) String name,
        @NotBlank @Pattern(regexp = "[0-9]{8,13}") String barcode,
        @NotNull @DecimalMin("0.00") @Digits(integer = 10, fraction = 2) BigDecimal price,
        @Min(0) Integer stockQuantity) {
}
