package com.syncpos.repository;

import com.syncpos.domain.entity.SyncBatch;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.UUID;

/**
 * Batch evidence persistence.
 */
public interface SyncBatchRepository extends JpaRepository<SyncBatch, UUID> {
}
