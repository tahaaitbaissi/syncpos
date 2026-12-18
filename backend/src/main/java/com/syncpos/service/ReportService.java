package com.syncpos.service;

import com.syncpos.api.dto.SalesReportResponse;
import com.syncpos.api.dto.SalesReportRow;
import com.syncpos.api.dto.SalesTotals;
import com.syncpos.api.dto.StockReportResponse;
import com.syncpos.api.dto.StockReportRow;
import com.syncpos.domain.entity.Product;
import com.syncpos.domain.entity.Transaction;
import com.syncpos.domain.entity.TransactionLineItem;
import com.syncpos.repository.ProductRepository;
import com.syncpos.repository.TransactionLineItemRepository;
import com.syncpos.repository.TransactionRepository;
import org.springframework.data.domain.Sort;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.UUID;

/**
 * Sales and stock reporting.
 */
@Service
public class ReportService {

    private static final Set<String> GROUPS =
            Set.of("day", "product", "category", "cashier");

    private final TransactionRepository transactionRepository;
    private final TransactionLineItemRepository lineItemRepository;
    private final ProductRepository productRepository;

    /**
     * Creates the service.
     *
     * @param transactionRepository transaction repository
     * @param lineItemRepository line repository
     * @param productRepository product repository
     */
    public ReportService(
            TransactionRepository transactionRepository,
            TransactionLineItemRepository lineItemRepository,
            ProductRepository productRepository) {
        this.transactionRepository = transactionRepository;
        this.lineItemRepository = lineItemRepository;
        this.productRepository = productRepository;
    }

    /**
     * Builds a sales report from accepted transactions.
     *
     * @param from start date, inclusive
     * @param to end date, inclusive
     * @param groupBy day, product, category or cashier
     * @return report
     */
    @Transactional(readOnly = true)
    public SalesReportResponse sales(LocalDate from, LocalDate to, String groupBy) {
        if (from == null || to == null || from.isAfter(to)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "VALIDATION_ERROR",
                    "from and to are required and from must not be after to.");
        }
        String group = groupBy == null || groupBy.isBlank() ? "day" : groupBy;
        if (!GROUPS.contains(group)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "VALIDATION_ERROR",
                    "group_by must be day, product, category or cashier.");
        }

        Instant fromInstant = from.atStartOfDay(ZoneOffset.UTC).toInstant();
        Instant toExclusive = to.plusDays(1).atStartOfDay(ZoneOffset.UTC).toInstant();
        List<Transaction> transactions = transactionRepository
                .findByReceivedAtGreaterThanEqualAndReceivedAtLessThan(fromInstant, toExclusive);
        Map<UUID, List<TransactionLineItem>> linesByTx = transactions.isEmpty()
                ? Map.of()
                : lineItemRepository.findByTransactionUuidIn(
                                transactions.stream().map(Transaction::getUuid).toList())
                        .stream()
                        .collect(java.util.stream.Collectors.groupingBy(
                                line -> line.getTransaction().getUuid()));

        Map<String, Accumulator> groups = new TreeMap<>();
        Accumulator totals = new Accumulator();
        for (Transaction transaction : transactions) {
            List<TransactionLineItem> lines = linesByTx.getOrDefault(
                    transaction.getUuid(), List.of());
            BigDecimal lineGross = BigDecimal.ZERO;
            BigDecimal lineDiscount = BigDecimal.ZERO;
            for (TransactionLineItem line : lines) {
                lineGross = lineGross.add(line.getUnitPrice()
                        .multiply(BigDecimal.valueOf(line.getQuantity())));
                lineDiscount = lineDiscount.add(line.getDiscountAmount());
            }
            BigDecimal globalDiscount = transaction.getGlobalDiscountAmount();
            totals.add(lineGross, lineDiscount.add(globalDiscount),
                    transaction.getTotalAmount(), transaction.getUuid());

            switch (group) {
                case "day" -> groups.computeIfAbsent(
                                transaction.getReceivedAt().atZone(ZoneOffset.UTC)
                                        .toLocalDate().toString(),
                                ignored -> new Accumulator())
                        .add(lineGross, lineDiscount.add(globalDiscount),
                                transaction.getTotalAmount(), transaction.getUuid());
                case "cashier" -> groups.computeIfAbsent(
                                transaction.getCashier().getUsername(),
                                ignored -> new Accumulator())
                        .add(lineGross, lineDiscount.add(globalDiscount),
                                transaction.getTotalAmount(), transaction.getUuid());
                case "product", "category" -> addLineGroups(
                        groups, group, lines, globalDiscount, transaction);
                default -> throw new IllegalStateException("Unhandled group " + group);
            }
        }

        List<SalesReportRow> rows = new ArrayList<>();
        for (Map.Entry<String, Accumulator> entry : groups.entrySet()) {
            Accumulator value = entry.getValue();
            rows.add(new SalesReportRow(
                    entry.getKey(),
                    value.gross,
                    value.discounts,
                    value.net,
                    value.transactions.size()));
        }
        return new SalesReportResponse(
                from, to, group,
                new SalesTotals(
                        totals.gross, totals.discounts, totals.net,
                        totals.transactions.size()),
                rows);
    }

    /**
     * Returns a stock snapshot.
     *
     * @return stock report
     */
    @Transactional(readOnly = true)
    public StockReportResponse stock() {
        List<StockReportRow> rows = productRepository
                .findAllWithCategoryOrderByName().stream()
                .map(this::toStockRow)
                .toList();
        return new StockReportResponse(rows, Instant.now());
    }

    private void addLineGroups(
            Map<String, Accumulator> groups,
            String group,
            List<TransactionLineItem> lines,
            BigDecimal globalDiscount,
            Transaction transaction) {
        BigDecimal totalGross = lines.stream()
                .map(line -> line.getUnitPrice()
                        .multiply(BigDecimal.valueOf(line.getQuantity())))
                .reduce(BigDecimal.ZERO, BigDecimal::add);
        List<LineValue> values = allocate(lines, totalGross, globalDiscount);

        for (LineValue value : values) {
            String key = "product".equals(group)
                    ? value.line.getProduct().getName()
                    : categoryName(value.line.getProduct());
            groups.computeIfAbsent(key, ignored -> new Accumulator())
                    .add(value.gross, value.discounts, value.net, transaction.getUuid());
        }
    }

    private List<LineValue> allocate(
            List<TransactionLineItem> lines, BigDecimal totalGross, BigDecimal globalDiscount) {
        List<LineValue> values = new ArrayList<>();
        BigDecimal allocatedGlobal = BigDecimal.ZERO;
        for (int index = 0; index < lines.size(); index++) {
            TransactionLineItem line = lines.get(index);
            BigDecimal gross = line.getUnitPrice()
                    .multiply(BigDecimal.valueOf(line.getQuantity()));
            BigDecimal globalShare;
            if (index == lines.size() - 1) {
                globalShare = globalDiscount.subtract(allocatedGlobal);
            } else if (totalGross.signum() == 0) {
                globalShare = BigDecimal.ZERO;
            } else {
                globalShare = globalDiscount.multiply(gross)
                        .divide(totalGross, 2, RoundingMode.HALF_UP);
                allocatedGlobal = allocatedGlobal.add(globalShare);
            }
            BigDecimal discounts = line.getDiscountAmount().add(globalShare);
            BigDecimal net = gross.subtract(discounts).setScale(2, RoundingMode.HALF_UP);
            values.add(new LineValue(line, gross, discounts, net));
        }
        return values;
    }

    private StockReportRow toStockRow(Product product) {
        return new StockReportRow(
                product.getId(),
                product.getName(),
                categoryName(product),
                product.getStockQuantity(),
                product.getPrice(),
                product.isActive(),
                product.getUpdatedAt());
    }

    private String categoryName(Product product) {
        return product.getCategory() == null ? "Sans catégorie" : product.getCategory().getName();
    }

    private static final class Accumulator {
        private BigDecimal gross = BigDecimal.ZERO;
        private BigDecimal discounts = BigDecimal.ZERO;
        private BigDecimal net = BigDecimal.ZERO;
        private final Set<UUID> transactions = new HashSet<>();

        void add(BigDecimal gross, BigDecimal discounts, BigDecimal net, UUID transaction) {
            this.gross = this.gross.add(gross);
            this.discounts = this.discounts.add(discounts);
            this.net = this.net.add(net);
            this.transactions.add(transaction);
        }
    }

    private record LineValue(
            TransactionLineItem line,
            BigDecimal gross,
            BigDecimal discounts,
            BigDecimal net) {
    }
}
