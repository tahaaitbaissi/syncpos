package com.syncpos;

import com.syncpos.api.dto.SalesReportResponse;
import com.syncpos.api.dto.StockReportResponse;
import com.syncpos.domain.entity.Product;
import com.syncpos.domain.entity.Transaction;
import com.syncpos.domain.entity.TransactionLineItem;
import com.syncpos.domain.entity.User;
import com.syncpos.domain.enums.PaymentMethod;
import com.syncpos.repository.ProductRepository;
import com.syncpos.repository.TransactionLineItemRepository;
import com.syncpos.repository.TransactionRepository;
import com.syncpos.repository.UserRepository;
import com.syncpos.service.ReportService;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Sales aggregation and stock snapshot.
 */
@SpringBootTest(properties = {"spring.flyway.enabled=true"})
@ActiveProfiles("test")
@Transactional
class ReportServiceIntegrationTest extends AbstractIntegrationTest {

    @Autowired
    private ReportService reportService;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private ProductRepository productRepository;

    @Autowired
    private TransactionRepository transactionRepository;

    @Autowired
    private TransactionLineItemRepository lineItemRepository;

    @Test
    void aggregatesSalesByDayProductCategoryAndCashier() {
        User cashier = userRepository.findByUsernameIgnoreCaseAndActiveTrue("cashier").orElseThrow();
        Product product = productRepository.findByBarcode("4006381333931").orElseThrow();

        Transaction transaction = new Transaction();
        transaction.setUuid(UUID.randomUUID());
        transaction.setCashier(cashier);
        transaction.setDeviceId("POS-REPORT");
        transaction.setClientCreatedAt(Instant.parse("2026-11-20T11:55:00Z"));
        transaction.setReceivedAt(Instant.parse("2026-11-20T12:00:00Z"));
        transaction.setReportedTotalAmount(new BigDecimal("18.00"));
        transaction.setTotalAmount(new BigDecimal("18.00"));
        transaction.setGlobalDiscountAmount(BigDecimal.ZERO);
        transaction.setPaymentMethod(PaymentMethod.CASH);
        transactionRepository.saveAndFlush(transaction);

        TransactionLineItem line = new TransactionLineItem();
        line.setTransaction(transaction);
        line.setProduct(product);
        line.setProductNameSnapshot(product.getName());
        line.setQuantity(2);
        line.setUnitPrice(new BigDecimal("10.00"));
        line.setDiscountAmount(new BigDecimal("2.00"));
        line.setLineTotal(new BigDecimal("18.00"));
        lineItemRepository.saveAndFlush(line);

        SalesReportResponse day = reportService.sales(
                LocalDate.of(2026, 11, 20), LocalDate.of(2026, 11, 20), "day");
        assertThat(day.totals().grossSales()).isEqualByComparingTo("20.00");
        assertThat(day.totals().discounts()).isEqualByComparingTo("2.00");
        assertThat(day.totals().netSales()).isEqualByComparingTo("18.00");
        assertThat(day.totals().transactionCount()).isEqualTo(1);
        assertThat(day.rows()).singleElement().satisfies(row -> {
            assertThat(row.key()).isEqualTo("2026-11-20");
            assertThat(row.transactionCount()).isEqualTo(1);
        });

        SalesReportResponse productReport = reportService.sales(
                LocalDate.of(2026, 11, 20), LocalDate.of(2026, 11, 20), "product");
        assertThat(productReport.rows()).singleElement()
                .satisfies(row -> assertThat(row.key()).isEqualTo(product.getName()));

        SalesReportResponse categoryReport = reportService.sales(
                LocalDate.of(2026, 11, 20), LocalDate.of(2026, 11, 20), "category");
        assertThat(categoryReport.rows()).singleElement()
                .satisfies(row -> assertThat(row.key()).isEqualTo("Boissons"));

        SalesReportResponse cashierReport = reportService.sales(
                LocalDate.of(2026, 11, 20), LocalDate.of(2026, 11, 20), "cashier");
        assertThat(cashierReport.rows()).singleElement()
                .satisfies(row -> assertThat(row.key()).isEqualTo("cashier"));
    }

    @Test
    void stockSnapshotContainsProducts() {
        StockReportResponse report = reportService.stock();

        assertThat(report.items()).isNotEmpty();
        assertThat(report.items()).anySatisfy(row -> {
            assertThat(row.productId()).isNotNull();
            assertThat(row.stockQuantity()).isGreaterThanOrEqualTo(0);
        });
    }
}
