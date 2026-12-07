package com.syncpos.repository;

import com.syncpos.domain.entity.TransactionLineItem;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.UUID;

/**
 * Sale line persistence.
 */
public interface TransactionLineItemRepository extends JpaRepository<TransactionLineItem, Long> {

    List<TransactionLineItem> findByTransactionUuid(UUID transactionUuid);
}
