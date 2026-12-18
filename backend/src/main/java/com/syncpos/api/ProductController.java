package com.syncpos.api;

import com.syncpos.api.dto.PageResponse;
import com.syncpos.api.dto.ProductRequest;
import com.syncpos.api.dto.ProductResponse;
import com.syncpos.domain.entity.Product;
import com.syncpos.service.ProductService;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.net.URI;
import java.time.Instant;

/**
 * Product endpoints.
 */
@Tag(name = "Products", description = "Catalogue products")
@RestController
@RequestMapping("/api/v1/products")
public class ProductController {

    private static final int MAX_PAGE_SIZE = 100;

    private final ProductService productService;

    /**
     * Creates the controller.
     *
     * @param productService product service
     */
    public ProductController(ProductService productService) {
        this.productService = productService;
    }

    /**
     * Searches active products.
     *
     * @param q optional name/barcode fragment
     * @param categoryId optional category filter
     * @param updatedSince optional delta timestamp
     * @param page zero-based page
     * @param size page size
     * @return paginated products
     */
    @GetMapping
    @PreAuthorize("hasAnyRole('ROLE_CASHIER', 'ROLE_MANAGER')")
    public PageResponse<ProductResponse> list(
            @RequestParam(required = false) String q,
            @RequestParam(name = "category_id", required = false) Long categoryId,
            @RequestParam(name = "updated_since", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant updatedSince,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size) {
        int safePage = Math.max(page, 0);
        int safeSize = Math.min(Math.max(size, 1), MAX_PAGE_SIZE);
        Page<Product> result = productService.search(
                q,
                categoryId,
                updatedSince,
                PageRequest.of(safePage, safeSize, Sort.by("name").ascending()));
        return new PageResponse<>(
                result.getContent().stream().map(this::toResponse).toList(),
                safePage,
                safeSize,
                result.getTotalElements());
    }

    /**
     * Returns one active product.
     *
     * @param id product identifier
     * @return product
     */
    @GetMapping("/{id}")
    @PreAuthorize("hasAnyRole('ROLE_CASHIER', 'ROLE_MANAGER')")
    public ProductResponse get(@PathVariable Long id) {
        return toResponse(productService.getActive(id));
    }

    /**
     * Creates a product.
     *
     * @param request product payload
     * @return created product
     */
    @PostMapping
    @PreAuthorize("hasRole('ROLE_MANAGER')")
    public ResponseEntity<ProductResponse> create(@Valid @RequestBody ProductRequest request) {
        ProductResponse response = toResponse(productService.create(request));
        return ResponseEntity.created(URI.create("/api/v1/products/" + response.id()))
                .body(response);
    }

    /**
     * Updates a product. Stock is not changed by this route.
     *
     * @param id product identifier
     * @param request product payload
     * @return updated product
     */
    @PutMapping("/{id}")
    @PreAuthorize("hasRole('ROLE_MANAGER')")
    public ProductResponse update(
            @PathVariable Long id, @Valid @RequestBody ProductRequest request) {
        return toResponse(productService.update(id, request));
    }

    /**
     * Soft-deactivates a product.
     *
     * @param id product identifier
     * @return 204
     */
    @DeleteMapping("/{id}")
    @PreAuthorize("hasRole('ROLE_MANAGER')")
    public ResponseEntity<Void> deactivate(@PathVariable Long id) {
        productService.deactivate(id);
        return ResponseEntity.noContent().build();
    }

    private ProductResponse toResponse(Product product) {
        return new ProductResponse(
                product.getId(),
                product.getCategory() == null ? null : product.getCategory().getId(),
                product.getName(),
                product.getBarcode(),
                product.getPrice(),
                product.getStockQuantity(),
                product.isActive(),
                product.getUpdatedAt());
    }
}
