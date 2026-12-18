package com.syncpos.repository;

import com.syncpos.domain.entity.Transaction;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

/**
 * Accepted sale persistence.
 */
public interface TransactionRepository extends JpaRepository<Transaction, UUID> {

    long countByReceivedAtBetween(Instant from, Instant to);

    @EntityGraph(attributePaths = {"cashier"})
    List<Transaction> findByReceivedAtGreaterThanEqualAndReceivedAtLessThan(
            Instant from, Instant to);
}
