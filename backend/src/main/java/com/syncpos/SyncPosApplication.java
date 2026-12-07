package com.syncpos;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;

/**
 * SyncPOS backend entry point.
 */
@SpringBootApplication
@ConfigurationPropertiesScan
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
