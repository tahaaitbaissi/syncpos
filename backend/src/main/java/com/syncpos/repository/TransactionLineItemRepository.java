package com.syncpos.repository;

import com.syncpos.domain.entity.TransactionLineItem;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Collection;
import java.util.List;
import java.util.UUID;

/**
 * Sale line persistence.
 */
public interface TransactionLineItemRepository extends JpaRepository<TransactionLineItem, Long> {

    List<TransactionLineItem> findByTransactionUuid(UUID transactionUuid);

    @EntityGraph(attributePaths = {"product", "product.category"})
    List<TransactionLineItem> findByTransactionUuidIn(Collection<UUID> transactionUuids);
}
