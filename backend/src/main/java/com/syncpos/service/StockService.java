package com.syncpos.service;

import com.syncpos.api.dto.StockAdjustmentRequest;
import com.syncpos.domain.entity.Product;
import com.syncpos.domain.entity.StockMovement;
import com.syncpos.domain.entity.User;
import com.syncpos.domain.enums.StockMovementType;
import com.syncpos.repository.ProductRepository;
import com.syncpos.repository.StockMovementRepository;
import com.syncpos.repository.UserRepository;
import jakarta.persistence.EntityManager;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;

/**
 * Stock read, adjustment and ledger use cases.
 */
@Service
public class StockService {

    private final ProductRepository productRepository;
    private final StockMovementRepository movementRepository;
    private final UserRepository userRepository;
    private final ProductService productService;
    private final EntityManager entityManager;

    /**
     * Creates the service.
     *
     * @param productRepository product repository
     * @param movementRepository movement repository
     * @param userRepository user repository
     * @param productService product service
     * @param entityManager JPA entity manager
     */
    public StockService(
            ProductRepository productRepository,
            StockMovementRepository movementRepository,
            UserRepository userRepository,
            ProductService productService,
            EntityManager entityManager) {
        this.productRepository = productRepository;
        this.movementRepository = movementRepository;
        this.userRepository = userRepository;
        this.productService = productService;
        this.entityManager = entityManager;
    }

    /**
     * Returns current stock for a product.
     *
     * @param productId product identifier
     * @return product
     */
    @Transactional(readOnly = true)
    public Product stock(Long productId) {
        return productService.require(productId);
    }

    /**
     * Returns the stock ledger for a product.
     *
     * @param productId product identifier
     * @param pageable pagination
     * @return movement page
     */
    @Transactional(readOnly = true)
    public Page<StockMovement> movements(Long productId, Pageable pageable) {
        productService.require(productId);
        return movementRepository.findByProductIdOrderByCreatedAtDesc(productId, pageable);
    }

    /**
     * Applies a delta or a counted quantity and records the movement.
     *
     * @param productId product identifier
     * @param request adjustment payload
     * @param actorId manager user id
     * @return updated product
     */
    @Transactional
    public Product adjust(Long productId, StockAdjustmentRequest request, Long actorId) {
        if ((request.delta() == null) == (request.countedQuantity() == null)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "VALIDATION_ERROR",
                    "Supply exactly one of delta or counted_quantity.");
        }
        if (request.countedQuantity() != null && request.countedQuantity() < 0) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "VALIDATION_ERROR",
                    "counted_quantity must be zero or positive.");
        }

        Product product = productService.require(productId);
        int delta = request.countedQuantity() == null
                ? request.delta()
                : request.countedQuantity() - product.getStockQuantity();
        if (delta == 0) {
            return product;
        }

        int updated = productRepository.adjustStock(productId, delta, Instant.now());
        if (updated == 0) {
            throw new InsufficientStockException(
                    "The adjustment would make stock negative.");
        }
        entityManager.refresh(product);

        StockMovement movement = new StockMovement();
        movement.setProduct(product);
        movement.setMovementType(StockMovementType.ADJUSTMENT);
        movement.setQuantityDelta(delta);
        movement.setReason(request.reason().trim());
        User actor = userRepository.findById(actorId).orElse(null);
        movement.setCreatedBy(actor);
        movementRepository.save(movement);

        return productRepository.findById(productId).orElseThrow();
    }
}
