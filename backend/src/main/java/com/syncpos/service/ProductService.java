package com.syncpos.service;

import com.syncpos.api.dto.ProductRequest;
import com.syncpos.domain.entity.Category;
import com.syncpos.domain.entity.Product;
import com.syncpos.repository.ProductRepository;
import jakarta.persistence.EntityNotFoundException;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;

/**
 * Product use cases with soft deactivation and barcode validation.
 */
@Service
public class ProductService {

    private final ProductRepository productRepository;
    private final CategoryService categoryService;

    /**
     * Creates the service.
     *
     * @param productRepository product repository
     * @param categoryService category service
     */
    public ProductService(ProductRepository productRepository, CategoryService categoryService) {
        this.productRepository = productRepository;
        this.categoryService = categoryService;
    }

    /**
     * Searches active products.
     *
     * @param q optional name/barcode fragment
     * @param categoryId optional category filter
     * @param updatedSince optional delta timestamp
     * @param pageable pagination
     * @return matching page
     */
    @Transactional(readOnly = true)
    public Page<Product> search(
            String q, Long categoryId, Instant updatedSince, Pageable pageable) {
        String query = q == null || q.isBlank() ? null : q.trim();
        Instant effectiveUpdatedSince = updatedSince == null ? Instant.EPOCH : updatedSince;
        return productRepository.searchActive(
                query, categoryId, effectiveUpdatedSince, pageable);
    }

    /**
     * Loads an active product.
     *
     * @param id product identifier
     * @return active product
     */
    @Transactional(readOnly = true)
    public Product getActive(Long id) {
        return productRepository.findByIdAndActiveTrue(id)
                .orElseThrow(() -> new EntityNotFoundException("Product not found."));
    }

    /**
     * Creates a product.
     *
     * @param request product payload
     * @return created product
     */
    @Transactional
    public Product create(ProductRequest request) {
        validateBarcode(request.barcode());
        if (productRepository.existsByBarcode(request.barcode())) {
            throw new DuplicateBarcodeException("A product with this barcode already exists.");
        }
        Category category = categoryService.requireActive(request.categoryId());

        Product product = new Product();
        product.setCategory(category);
        product.setName(request.name().trim());
        product.setBarcode(request.barcode());
        product.setPrice(request.price());
        product.setStockQuantity(request.stockQuantity() == null ? 0 : request.stockQuantity());
        product.setActive(true);
        return productRepository.save(product);
    }

    /**
     * Updates name, category, barcode and price. Stock is intentionally not changed here.
     *
     * @param id product identifier
     * @param request product payload
     * @return updated product
     */
    @Transactional
    public Product update(Long id, ProductRequest request) {
        validateBarcode(request.barcode());
        Product product = require(id);
        if (productRepository.existsByBarcodeAndIdNot(request.barcode(), id)) {
            throw new DuplicateBarcodeException("A product with this barcode already exists.");
        }
        Category category = categoryService.requireActive(request.categoryId());
        product.setCategory(category);
        product.setName(request.name().trim());
        product.setBarcode(request.barcode());
        product.setPrice(request.price());
        return productRepository.save(product);
    }

    /**
     * Soft-deactivates a product.
     *
     * @param id product identifier
     */
    @Transactional
    public void deactivate(Long id) {
        Product product = require(id);
        product.setActive(false);
        productRepository.save(product);
    }

    /**
     * Loads any product for stock operations.
     *
     * @param id product identifier
     * @return product
     */
    @Transactional(readOnly = true)
    public Product require(Long id) {
        return productRepository.findById(id)
                .orElseThrow(() -> new EntityNotFoundException("Product not found."));
    }

    private void validateBarcode(String barcode) {
        if (!BarcodeValidator.isValid(barcode)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "VALIDATION_ERROR",
                    "The barcode is invalid.");
        }
    }
}
