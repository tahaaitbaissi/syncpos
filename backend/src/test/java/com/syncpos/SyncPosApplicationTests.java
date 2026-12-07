package com.syncpos;

import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;

/**
 * Proves that the Spring application context can start.
 */
@SpringBootTest
@ActiveProfiles("test")
class SyncPosApplicationTests extends AbstractIntegrationTest {

    @Test
    void contextLoads() {
    }
}
