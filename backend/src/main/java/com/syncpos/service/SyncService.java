package com.syncpos.service;

import com.syncpos.api.dto.SyncBatchRequest;
import com.syncpos.api.dto.SyncBatchResponse;
import com.syncpos.api.dto.SyncItemResult;
import com.syncpos.api.dto.SyncLineItemRequest;
import com.syncpos.api.dto.SyncSummary;
import com.syncpos.api.dto.SyncTransactionRequest;
import com.syncpos.config.SyncPosProperties;
import com.syncpos.domain.entity.Product;
import com.syncpos.domain.entity.User;
import com.syncpos.repository.ProductRepository;
import com.syncpos.repository.UserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.function.Function;
import java.util.stream.Collectors;

/**
 * Orchestrates a batch of independent per-item sync transactions.
 */
@Service
public class SyncService {

    private static final Logger LOG = LoggerFactory.getLogger(SyncService.class);

    private final SyncItemProcessor itemProcessor;
    private final SyncPosProperties properties;
    private final UserRepository userRepository;
    private final ProductRepository productRepository;

    /**
     * Creates the service.
     *
     * @param itemProcessor per-item processor
     * @param properties application configuration
     * @param userRepository user repository
     * @param productRepository product repository
     */
    public SyncService(
            SyncItemProcessor itemProcessor,
            SyncPosProperties properties,
            UserRepository userRepository,
            ProductRepository productRepository) {
        this.itemProcessor = itemProcessor;
        this.properties = properties;
        this.userRepository = userRepository;
        this.productRepository = productRepository;
    }

    /**
     * Processes a batch and returns one result per transaction.
     *
     * @param cashierId authenticated cashier id
     * @param request batch payload
     * @return batch response
     */
    public SyncBatchResponse processBatch(Long cashierId, SyncBatchRequest request) {
        int max = properties.getSync().getMaxBatchSize();
        if (request.transactions().size() > max) {
            throw new SyncBatchTooLargeException(
                    "A batch may contain at most " + max + " transactions.");
        }

        boolean cashierActive = userRepository.findById(cashierId)
                .filter(User::isActive)
                .isPresent();

        Set<Long> productIds = request.transactions().stream()
                .filter(tx -> tx.lineItems() != null)
                .flatMap(tx -> tx.lineItems().stream())
                .map(SyncLineItemRequest::productId)
                .filter(java.util.Objects::nonNull)
                .collect(Collectors.toSet());
        Map<Long, Product> activeProducts = productIds.isEmpty()
                ? Map.of()
                : productRepository.findAllByIdInAndActiveTrue(productIds).stream()
                        .collect(Collectors.toMap(Product::getId, Function.identity()));

        List<SyncItemResult> results = new ArrayList<>();
        for (SyncTransactionRequest transaction : request.transactions()) {
            try {
                results.add(itemProcessor.process(
                        cashierId, cashierActive, request.deviceId(), transaction, activeProducts));
            } catch (ApiException exception) {
                results.add(SyncItemResult.rejected(
                        transaction.uuid(),
                        exception.getErrorCode(),
                        exception.getMessage()));
            } catch (InvalidCredentialsException exception) {
                results.add(SyncItemResult.rejected(
                        transaction.uuid(), "UNAUTHORIZED", exception.getMessage()));
            } catch (RuntimeException exception) {
                LOG.error("Unexpected sync failure for transaction {}", transaction.uuid(),
                        exception);
                results.add(SyncItemResult.retry(
                        transaction.uuid(),
                        "INTERNAL_RETRY",
                        "The transaction could not be processed; retry later."));
            }
        }

        int accepted = (int) results.stream()
                .filter(result -> "ACCEPTED".equals(result.status())).count();
        int duplicate = (int) results.stream()
                .filter(result -> "DUPLICATE".equals(result.status())).count();
        int rejected = (int) results.stream()
                .filter(result -> "REJECTED".equals(result.status())).count();
        int retry = (int) results.stream()
                .filter(result -> "RETRY".equals(result.status())).count();

        return new SyncBatchResponse(
                UUID.randomUUID(),
                Instant.now(),
                new SyncSummary(accepted, duplicate, rejected, retry),
                results);
    }
}
