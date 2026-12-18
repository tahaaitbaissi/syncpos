package com.syncpos.service;

import com.syncpos.api.dto.SyncItemResult;
import com.syncpos.api.dto.SyncLineItemRequest;
import com.syncpos.api.dto.SyncTransactionRequest;
import com.syncpos.domain.entity.Product;
import com.syncpos.domain.entity.StockMovement;
import com.syncpos.domain.entity.Transaction;
import com.syncpos.domain.entity.TransactionLineItem;
import com.syncpos.domain.entity.User;
import com.syncpos.domain.enums.StockMovementType;
import com.syncpos.repository.ProductRepository;
import com.syncpos.repository.StockMovementRepository;
import com.syncpos.repository.TransactionLineItemRepository;
import com.syncpos.repository.TransactionRepository;
import com.syncpos.repository.UserRepository;
import jakarta.persistence.EntityManager;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/**
 * Processes one sync transaction in its own database transaction.
 */
@Service
public class SyncItemProcessor {

    private static final BigDecimal CENT = new BigDecimal("0.01");

    private final TransactionRepository transactionRepository;
    private final TransactionLineItemRepository lineItemRepository;
    private final ProductRepository productRepository;
    private final StockMovementRepository movementRepository;
    private final UserRepository userRepository;
    private final EntityManager entityManager;

    /**
     * Creates the processor.
     *
     * @param transactionRepository transaction repository
     * @param lineItemRepository line repository
     * @param productRepository product repository
     * @param movementRepository stock movement repository
     * @param userRepository user repository
     * @param entityManager entity manager
     */
    public SyncItemProcessor(
            TransactionRepository transactionRepository,
            TransactionLineItemRepository lineItemRepository,
            ProductRepository productRepository,
            StockMovementRepository movementRepository,
            UserRepository userRepository,
            EntityManager entityManager) {
        this.transactionRepository = transactionRepository;
        this.lineItemRepository = lineItemRepository;
        this.productRepository = productRepository;
        this.movementRepository = movementRepository;
        this.userRepository = userRepository;
        this.entityManager = entityManager;
    }

    /**
     * Accepts a transaction, or returns the stored duplicate.
     *
     * @param cashierId JWT cashier identifier
     * @param deviceId batch device identifier
     * @param request transaction payload
     * @return accepted or duplicate result
     */
    @Transactional
    public SyncItemResult process(
            Long cashierId, String deviceId, SyncTransactionRequest request) {
        boolean cashierActive = userRepository.findById(cashierId)
                .filter(User::isActive)
                .isPresent();
        return process(cashierId, cashierActive, deviceId, request, null);
    }

    /**
     * Accepts a transaction, or returns the stored duplicate, using batch-prefetched metadata.
     *
     * @param cashierId JWT cashier identifier
     * @param cashierActive whether the cashier is active
     * @param deviceId batch device identifier
     * @param request transaction payload
     * @param activeProducts optional prefetched active products keyed by ID
     * @return accepted or duplicate result
     */
    @Transactional
    public SyncItemResult process(
            Long cashierId,
            boolean cashierActive,
            String deviceId,
            SyncTransactionRequest request,
            Map<Long, Product> activeProducts) {
        if (request.uuid() == null) {
            throw new InvalidLineItemException("Transaction uuid is required.");
        }

        // Serialize concurrent deliveries of the same UUID before the existence check.
        entityManager.createNativeQuery(
                        "select pg_advisory_xact_lock(hashtextextended(:uuid, 0::bigint))")
                .setParameter("uuid", request.uuid().toString())
                .getSingleResult();

        var existing = transactionRepository.findById(request.uuid());
        if (existing.isPresent()) {
            return SyncItemResult.duplicate(
                    existing.get().getUuid(), existing.get().getTotalAmount());
        }

        if (!cashierActive) {
            throw new InvalidCredentialsException("Cashier is not active.");
        }
        User cashier = entityManager.getReference(User.class, cashierId);

        if (request.lineItems() == null || request.lineItems().isEmpty()) {
            throw new InvalidLineItemException("A sale must contain at least one line item.");
        }

        List<PreparedLine> prepared = new ArrayList<>();
        List<BigDecimal> lineTotals = new ArrayList<>();
        for (SyncLineItemRequest line : request.lineItems()) {
            Product product = activeProducts != null
                    ? activeProducts.get(line.productId())
                    : productRepository.findByIdAndActiveTrue(line.productId()).orElse(null);
            if (product == null) {
                throw new ApiException(HttpStatus.UNPROCESSABLE_ENTITY,
                        "PRODUCT_NOT_FOUND",
                        "Product " + line.productId() + " is unknown or inactive.");
            }
            if (line.quantity() <= 0) {
                throw new InvalidLineItemException("Quantity must be positive.");
            }
            BigDecimal unitPrice = line.unitPrice();
            BigDecimal discount = line.discountAmount() == null
                    ? BigDecimal.ZERO : line.discountAmount();
            if (unitPrice == null || unitPrice.signum() < 0 || discount.signum() < 0) {
                throw new InvalidLineItemException("Price and discount must be non-negative.");
            }
            BigDecimal gross = unitPrice
                    .multiply(BigDecimal.valueOf(line.quantity()))
                    .setScale(2, RoundingMode.HALF_UP);
            if (discount.compareTo(gross) > 0) {
                throw new InvalidLineItemException(
                        "A line discount cannot exceed the line gross amount.");
            }
            BigDecimal lineTotal = SaleTotals.lineTotal(unitPrice, line.quantity(), discount);
            lineTotals.add(lineTotal);
            prepared.add(new PreparedLine(product, line.quantity(), unitPrice, discount, lineTotal));
        }

        BigDecimal globalDiscount = request.globalDiscountAmount() == null
                ? BigDecimal.ZERO : request.globalDiscountAmount();
        if (globalDiscount.signum() < 0) {
            throw new InvalidLineItemException("Global discount must be non-negative.");
        }
        BigDecimal authoritativeTotal = SaleTotals.transactionTotal(lineTotals, globalDiscount);
        if (authoritativeTotal.signum() < 0) {
            throw new InvalidLineItemException("The sale total cannot be negative.");
        }
        if (request.reportedTotalAmount() == null
                || request.reportedTotalAmount().subtract(authoritativeTotal).abs()
                .compareTo(CENT) > 0) {
            throw new TotalMismatchException(
                    "The reported total does not match the server total.");
        }

        Instant now = Instant.now();
        for (PreparedLine line : prepared) {
            int updated = productRepository.adjustStock(
                    line.product().getId(), -line.quantity(), now);
            if (updated == 0) {
                throw new InsufficientStockException(
                        "Stock central insuffisant pour le produit "
                                + line.product().getId() + ".");
            }
        }

        Transaction transaction = new Transaction();
        transaction.setUuid(request.uuid());
        transaction.setCashier(cashier);
        transaction.setDeviceId(deviceId);
        transaction.setClientCreatedAt(request.clientCreatedAt());
        transaction.setReportedTotalAmount(request.reportedTotalAmount());
        transaction.setTotalAmount(authoritativeTotal);
        transaction.setGlobalDiscountAmount(globalDiscount);
        transaction.setPaymentMethod(request.paymentMethod());
        entityManager.persist(transaction);

        for (PreparedLine line : prepared) {
            Product productRef = entityManager.getReference(Product.class, line.product().getId());
            TransactionLineItem entity = new TransactionLineItem();
            entity.setTransaction(transaction);
            entity.setProduct(productRef);
            entity.setProductNameSnapshot(line.product().getName());
            entity.setQuantity(line.quantity());
            entity.setUnitPrice(line.unitPrice());
            entity.setDiscountAmount(line.discount());
            entity.setLineTotal(line.lineTotal());
            lineItemRepository.save(entity);

            StockMovement movement = new StockMovement();
            movement.setProduct(productRef);
            movement.setMovementType(StockMovementType.SALE);
            movement.setQuantityDelta(-line.quantity());
            movement.setReferenceUuid(transaction.getUuid());
            movement.setCreatedBy(cashier);
            movementRepository.save(movement);
        }

        return SyncItemResult.accepted(transaction.getUuid(), authoritativeTotal);
    }

    private record PreparedLine(
            Product product,
            int quantity,
            BigDecimal unitPrice,
            BigDecimal discount,
            BigDecimal lineTotal) {
    }
}
