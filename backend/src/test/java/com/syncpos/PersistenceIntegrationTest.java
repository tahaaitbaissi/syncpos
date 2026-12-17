package com.syncpos;

import com.syncpos.domain.entity.Product;
import com.syncpos.domain.entity.Transaction;
import com.syncpos.domain.entity.TransactionLineItem;
import com.syncpos.domain.entity.User;
import com.syncpos.domain.enums.PaymentMethod;
import com.syncpos.repository.ProductRepository;
import com.syncpos.repository.TransactionLineItemRepository;
import com.syncpos.repository.TransactionRepository;
import com.syncpos.repository.UserRepository;
import jakarta.persistence.EntityManager;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.core.io.ClassPathResource;
import org.springframework.jdbc.datasource.init.ResourceDatabasePopulator;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.transaction.annotation.Transactional;

import javax.sql.DataSource;
import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.sql.Connection;
import java.sql.Statement;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Verifies the entity/repository mapping against the Flyway schema and the demo seed.
 */
@SpringBootTest(properties = {"spring.flyway.enabled=true"})
@ActiveProfiles("test")
@Transactional
class PersistenceIntegrationTest extends AbstractIntegrationTest {

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private ProductRepository productRepository;

    @Autowired
    private TransactionRepository transactionRepository;

    @Autowired
    private TransactionLineItemRepository lineItemRepository;

    @Autowired
    private EntityManager entityManager;

    @Autowired
    private DataSource dataSource;

    @Test
    void demoSeedIsIdempotentAndReadable() {
        assertThat(userRepository.findByUsernameIgnoreCaseAndActiveTrue("manager")).isPresent();
        assertThat(userRepository.findByUsernameIgnoreCaseAndActiveTrue("cashier")).isPresent();
        assertThat(productRepository.findByBarcode("4006381333931")).isPresent();
    }

    @Test
    void demoSeedCanRunTwiceWithoutDuplicatingRows() throws Exception {
        long usersBefore = userRepository.count();
        long productsBefore = productRepository.count();

        String sql = new ClassPathResource("db/seed/R__seed_demo_data.sql")
                .getContentAsString(StandardCharsets.UTF_8);
        try (Connection conn = dataSource.getConnection();
             Statement stmt = conn.createStatement()) {
            stmt.execute(sql);
        }

        assertThat(userRepository.count()).isEqualTo(usersBefore);
        assertThat(productRepository.count()).isEqualTo(productsBefore);
    }

    @Test
    void savesAndReloadsTransactionWithLineItems() {
        User cashier = userRepository.findByUsernameIgnoreCaseAndActiveTrue("cashier").orElseThrow();
        Product product = productRepository.findByBarcode("4006381333931").orElseThrow();

        Transaction transaction = new Transaction();
        transaction.setUuid(UUID.randomUUID());
        transaction.setCashier(cashier);
        transaction.setDeviceId("POS-TEST-01");
        transaction.setClientCreatedAt(Instant.now());
        transaction.setReportedTotalAmount(new BigDecimal("13.00"));
        transaction.setTotalAmount(new BigDecimal("13.00"));
        transaction.setGlobalDiscountAmount(new BigDecimal("0.00"));
        transaction.setPaymentMethod(PaymentMethod.CASH);
        transactionRepository.save(transaction);

        TransactionLineItem line = new TransactionLineItem();
        line.setTransaction(transaction);
        line.setProduct(product);
        line.setProductNameSnapshot(product.getName());
        line.setQuantity(2);
        line.setUnitPrice(new BigDecimal("6.50"));
        line.setDiscountAmount(new BigDecimal("0.00"));
        line.setLineTotal(new BigDecimal("13.00"));
        lineItemRepository.save(line);

        entityManager.flush();
        entityManager.clear();

        Transaction reloaded = transactionRepository.findById(transaction.getUuid()).orElseThrow();
        List<TransactionLineItem> lines = lineItemRepository.findByTransactionUuid(reloaded.getUuid());

        assertThat(reloaded.getTotalAmount()).isEqualByComparingTo("13.00");
        assertThat(reloaded.getCashier().getUsername()).isEqualTo("cashier");
        assertThat(lines).hasSize(1);
        assertThat(lines.getFirst().getProductNameSnapshot()).isEqualTo(product.getName());
    }
}
