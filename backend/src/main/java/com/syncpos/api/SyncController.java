package com.syncpos.api;

import com.syncpos.api.dto.SyncBatchRequest;
import com.syncpos.api.dto.SyncBatchResponse;
import com.syncpos.security.UserPrincipal;
import com.syncpos.service.SyncService;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * Offline-sale batch sync endpoint.
 */
@Tag(name = "Sync", description = "Idempotent batch sync of offline sales")
@RestController
@RequestMapping("/api/v1/sync")
public class SyncController {

    private final SyncService syncService;

    /**
     * Creates the controller.
     *
     * @param syncService sync service
     */
    public SyncController(SyncService syncService) {
        this.syncService = syncService;
    }

    /**
     * Processes a batch of offline sales.
     *
     * @param request batch payload
     * @param principal authenticated cashier
     * @return per-item batch response
     */
    @PostMapping("/transactions")
    @PreAuthorize("hasRole('ROLE_CASHIER')")
    public SyncBatchResponse sync(
            @Valid @RequestBody SyncBatchRequest request,
            @AuthenticationPrincipal UserPrincipal principal) {
        return syncService.processBatch(principal.id(), request);
    }
}
