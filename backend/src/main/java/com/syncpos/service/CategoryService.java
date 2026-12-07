package com.syncpos.service;

import com.syncpos.api.dto.CategoryRequest;
import com.syncpos.domain.entity.Category;
import com.syncpos.repository.CategoryRepository;
import com.syncpos.repository.ProductRepository;
import jakarta.persistence.EntityNotFoundException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

/**
 * Category use cases with soft deactivation.
 */
@Service
public class CategoryService {

    private final CategoryRepository categoryRepository;
    private final ProductRepository productRepository;

    /**
     * Creates the service.
     *
     * @param categoryRepository category repository
     * @param productRepository product repository
     */
    public CategoryService(
            CategoryRepository categoryRepository,
            ProductRepository productRepository) {
        this.categoryRepository = categoryRepository;
        this.productRepository = productRepository;
    }

    /**
     * Lists categories.
     *
     * @param includeInactive whether inactive categories are included
     * @return categories ordered by name
     */
    @Transactional(readOnly = true)
    public List<Category> list(boolean includeInactive) {
        return includeInactive
                ? categoryRepository.findAllByOrderByNameAsc()
                : categoryRepository.findByActiveTrueOrderByNameAsc();
    }

    /**
     * Creates a category.
     *
     * @param request category payload
     * @return created category
     */
    @Transactional
    public Category create(CategoryRequest request) {
        Category category = new Category();
        category.setName(request.name().trim());
        category.setDescription(normaliseDescription(request.description()));
        category.setActive(true);
        return categoryRepository.save(category);
    }

    /**
     * Updates a category's label and description.
     *
     * @param id category identifier
     * @param request category payload
     * @return updated category
     */
    @Transactional
    public Category update(Long id, CategoryRequest request) {
        Category category = require(id);
        category.setName(request.name().trim());
        category.setDescription(normaliseDescription(request.description()));
        return categoryRepository.save(category);
    }

    /**
     * Soft-deactivates a category. A category with active products cannot be deactivated.
     *
     * @param id category identifier
     */
    @Transactional
    public void deactivate(Long id) {
        Category category = require(id);
        if (productRepository.existsByCategoryIdAndActiveTrue(id)) {
            throw new CategoryInUseException(
                    "Deactivate the category's active products first.");
        }
        category.setActive(false);
        categoryRepository.save(category);
    }

    /**
     * Loads an active category for product selection.
     *
     * @param id category identifier
     * @return active category
     */
    @Transactional(readOnly = true)
    public Category requireActive(Long id) {
        return categoryRepository.findByIdAndActiveTrue(id)
                .orElseThrow(() -> new EntityNotFoundException("Category not found."));
    }

    private Category require(Long id) {
        return categoryRepository.findById(id)
                .orElseThrow(() -> new EntityNotFoundException("Category not found."));
    }

    private String normaliseDescription(String description) {
        if (description == null) {
            return null;
        }
        String trimmed = description.trim();
        return trimmed.isEmpty() ? null : trimmed;
    }
}
