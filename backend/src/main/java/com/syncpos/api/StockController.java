package com.syncpos.api;

import com.syncpos.api.dto.PageResponse;
import com.syncpos.api.dto.StockAdjustmentRequest;
import com.syncpos.api.dto.StockMovementResponse;
import com.syncpos.api.dto.StockResponse;
import com.syncpos.domain.entity.Product;
import com.syncpos.domain.entity.StockMovement;
import com.syncpos.security.UserPrincipal;
import com.syncpos.service.StockService;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * Stock endpoints nested under the product resource.
 */
@Tag(name = "Stock", description = "Stock levels, ledger and adjustments")
@RestController
@RequestMapping("/api/v1/products")
public class StockController {

    private static final int MAX_PAGE_SIZE = 100;

    private final StockService stockService;

    /**
     * Creates the controller.
     *
     * @param stockService stock service
     */
    public StockController(StockService stockService) {
        this.stockService = stockService;
    }

    /**
     * Returns current stock.
     *
     * @param id product identifier
     * @return stock
     */
    @GetMapping("/{id}/stock")
    @PreAuthorize("hasAnyRole('ROLE_CASHIER', 'ROLE_MANAGER')")
    public StockResponse stock(@PathVariable Long id) {
        Product product = stockService.stock(id);
        return new StockResponse(product.getId(), product.getStockQuantity(), product.getUpdatedAt());
    }

    /**
     * Returns the stock ledger.
     *
     * @param id product identifier
     * @param page zero-based page
     * @param size page size
     * @return paginated movements
     */
    @GetMapping("/{id}/stock-movements")
    @PreAuthorize("hasRole('ROLE_MANAGER')")
    public PageResponse<StockMovementResponse> movements(
            @PathVariable Long id,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "50") int size) {
        int safePage = Math.max(page, 0);
        int safeSize = Math.min(Math.max(size, 1), MAX_PAGE_SIZE);
        Page<StockMovement> result = stockService.movements(
                id, PageRequest.of(safePage, safeSize));
        return new PageResponse<>(
                result.getContent().stream().map(this::toResponse).toList(),
                safePage,
                safeSize,
                result.getTotalElements());
    }

    /**
     * Applies a stock adjustment.
     *
     * @param id product identifier
     * @param request adjustment payload
     * @param principal manager principal
     * @return updated stock
     */
    @PostMapping("/{id}/stock-adjustments")
    @PreAuthorize("hasRole('ROLE_MANAGER')")
    public StockResponse adjust(
            @PathVariable Long id,
            @Valid @RequestBody StockAdjustmentRequest request,
            @AuthenticationPrincipal UserPrincipal principal) {
        Product product = stockService.adjust(id, request, principal.id());
        return new StockResponse(product.getId(), product.getStockQuantity(), product.getUpdatedAt());
    }

    private StockMovementResponse toResponse(StockMovement movement) {
        return new StockMovementResponse(
                movement.getId(),
                movement.getMovementType().name(),
                movement.getQuantityDelta(),
                movement.getReason(),
                movement.getReferenceUuid(),
                movement.getCreatedBy() == null ? null : movement.getCreatedBy().getId(),
                movement.getCreatedAt());
    }
}
