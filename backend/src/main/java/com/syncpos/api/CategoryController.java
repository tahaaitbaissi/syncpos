package com.syncpos.api;

import com.syncpos.api.dto.CategoryRequest;
import com.syncpos.api.dto.CategoryResponse;
import com.syncpos.api.dto.PageResponse;
import com.syncpos.domain.entity.Category;
import com.syncpos.domain.enums.Role;
import com.syncpos.security.UserPrincipal;
import com.syncpos.service.CategoryService;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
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
import java.util.List;

/**
 * Category endpoints.
 */
@Tag(name = "Categories", description = "Product categories (manager-managed)")
@RestController
@RequestMapping("/api/v1/categories")
public class CategoryController {

    private static final int MAX_PAGE_SIZE = 100;

    private final CategoryService categoryService;

    /**
     * Creates the controller.
     *
     * @param categoryService category service
     */
    public CategoryController(CategoryService categoryService) {
        this.categoryService = categoryService;
    }

    /**
     * Lists categories. Inactive entries are manager-only.
     *
     * @param includeInactive include inactive categories
     * @param page zero-based page
     * @param size page size
     * @param principal authenticated principal
     * @return paginated categories
     */
    @GetMapping
    @PreAuthorize("hasAnyRole('ROLE_CASHIER', 'ROLE_MANAGER')")
    public PageResponse<CategoryResponse> list(
            @RequestParam(name = "include_inactive", defaultValue = "false")
            boolean includeInactive,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size,
            @AuthenticationPrincipal UserPrincipal principal) {
        if (includeInactive && principal.role() != Role.ROLE_MANAGER) {
            throw new AccessDeniedException("Only managers can list inactive categories.");
        }
        List<CategoryResponse> items = categoryService.list(includeInactive).stream()
                .map(this::toResponse)
                .toList();
        return page(items, page, size);
    }

    /**
     * Creates a category.
     *
     * @param request category payload
     * @return created category
     */
    @PostMapping
    @PreAuthorize("hasRole('ROLE_MANAGER')")
    public ResponseEntity<CategoryResponse> create(@Valid @RequestBody CategoryRequest request) {
        CategoryResponse response = toResponse(categoryService.create(request));
        return ResponseEntity.created(URI.create("/api/v1/categories/" + response.id()))
                .body(response);
    }

    /**
     * Updates a category.
     *
     * @param id category identifier
     * @param request category payload
     * @return updated category
     */
    @PutMapping("/{id}")
    @PreAuthorize("hasRole('ROLE_MANAGER')")
    public CategoryResponse update(
            @PathVariable Long id, @Valid @RequestBody CategoryRequest request) {
        return toResponse(categoryService.update(id, request));
    }

    /**
     * Soft-deactivates a category.
     *
     * @param id category identifier
     * @return 204
     */
    @DeleteMapping("/{id}")
    @PreAuthorize("hasRole('ROLE_MANAGER')")
    public ResponseEntity<Void> deactivate(@PathVariable Long id) {
        categoryService.deactivate(id);
        return ResponseEntity.noContent().build();
    }

    private CategoryResponse toResponse(Category category) {
        return new CategoryResponse(
                category.getId(),
                category.getName(),
                category.getDescription(),
                category.isActive(),
                category.getCreatedAt());
    }

    private <T> PageResponse<T> page(List<T> items, int page, int size) {
        int safePage = Math.max(page, 0);
        int safeSize = Math.min(Math.max(size, 1), MAX_PAGE_SIZE);
        int from = Math.min(safePage * safeSize, items.size());
        int to = Math.min(from + safeSize, items.size());
        return new PageResponse<>(items.subList(from, to), safePage, safeSize, items.size());
    }
}
