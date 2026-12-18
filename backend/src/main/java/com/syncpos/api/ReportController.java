package com.syncpos.api;

import com.syncpos.api.dto.SalesReportResponse;
import com.syncpos.api.dto.StockReportResponse;
import com.syncpos.service.ReportService;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.LocalDate;

/**
 * Manager reports.
 */
@Tag(name = "Reports", description = "Manager sales and stock reports")
@RestController
@RequestMapping("/api/v1/reports")
public class ReportController {

    private final ReportService reportService;

    /**
     * Creates the controller.
     *
     * @param reportService report service
     */
    public ReportController(ReportService reportService) {
        this.reportService = reportService;
    }

    /**
     * Sales report.
     *
     * @param from inclusive start date
     * @param to inclusive end date
     * @param groupBy grouping key
     * @return report
     */
    @GetMapping("/sales")
    @PreAuthorize("hasRole('ROLE_MANAGER')")
    public SalesReportResponse sales(
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
            @RequestParam(name = "group_by", defaultValue = "day") String groupBy) {
        return reportService.sales(from, to, groupBy);
    }

    /**
     * Stock snapshot.
     *
     * @return stock report
     */
    @GetMapping("/stock")
    @PreAuthorize("hasRole('ROLE_MANAGER')")
    public StockReportResponse stock() {
        return reportService.stock();
    }
}
