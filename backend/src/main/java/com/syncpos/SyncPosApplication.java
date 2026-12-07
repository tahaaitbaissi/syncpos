package com.syncpos;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

/**
 * SyncPOS backend entry point.
 */
@SpringBootApplication
public class SyncPosApplication {

    /**
     * Starts the application.
     *
     * @param args command-line arguments
     */
    public static void main(String[] args) {
        SpringApplication.run(SyncPosApplication.class, args);
    }
}
