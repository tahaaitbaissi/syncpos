package com.syncpos;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.syncpos.service.SaleTotals;
import org.junit.jupiter.api.Test;

import java.math.BigDecimal;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class SaleTotalsVectorTest {

    private final ObjectMapper objectMapper = new ObjectMapper();

    @Test
    void javaTotalsMatchTheSharedSaleVectors() throws Exception {
        Path path = Path.of("..", "testdata", "sale-totals-vectors.json");
        if (!Files.exists(path)) {
            path = Path.of("testdata", "sale-totals-vectors.json");
        }
        assertThat(Files.exists(path)).as("Shared vectors must be present.").isTrue();

        JsonNode vectors = objectMapper.readTree(path.toFile());
        for (JsonNode vector : vectors) {
            List<BigDecimal> lineTotals = new ArrayList<>();
            for (JsonNode line : vector.get("lines")) {
                BigDecimal unitPrice = cents(line.get("unitPriceCents").asInt());
                BigDecimal discount = cents(line.get("discountCents").asInt());
                lineTotals.add(SaleTotals.lineTotal(
                        unitPrice, line.get("quantity").asInt(), discount));
            }

            BigDecimal globalDiscount = cents(vector.get("globalDiscountCents").asInt());
            BigDecimal total = SaleTotals.transactionTotal(lineTotals, globalDiscount);

            JsonNode expectedLineTotals = vector.get("lineTotalsCents");
            for (int index = 0; index < expectedLineTotals.size(); index++) {
                assertThat(lineTotals.get(index))
                        .as(vector.get("name").asText() + " line " + index)
                        .isEqualByComparingTo(cents(expectedLineTotals.get(index).asInt()));
            }
            assertThat(total)
                    .as(vector.get("name").asText() + " total")
                    .isEqualByComparingTo(cents(vector.get("totalCents").asInt()));
        }
    }

    private static BigDecimal cents(int value) {
        return BigDecimal.valueOf(value, 2);
    }
}
