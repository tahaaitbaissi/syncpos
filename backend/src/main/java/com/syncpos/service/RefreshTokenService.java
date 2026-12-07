package com.syncpos.service;

import com.syncpos.config.SyncPosProperties;
import com.syncpos.domain.entity.RefreshToken;
import com.syncpos.domain.entity.User;
import com.syncpos.repository.RefreshTokenRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Instant;
import java.util.Base64;
import java.util.HexFormat;

/**
 * Issues, hashes, rotates and revokes opaque refresh tokens.
 */
@Service
public class RefreshTokenService {

    private static final int TOKEN_BYTES = 32;

    private final RefreshTokenRepository repository;
    private final SyncPosProperties properties;
    private final SecureRandom random = new SecureRandom();

    /**
     * Creates the service.
     *
     * @param repository refresh-token repository
     * @param properties application configuration
     */
    public RefreshTokenService(
            RefreshTokenRepository repository,
            SyncPosProperties properties) {
        this.repository = repository;
        this.properties = properties;
    }

    /**
     * Issues a new refresh token and stores only its hash.
     *
     * @param user owning user
     * @return raw token, returned to the client exactly once
     */
    @Transactional
    public String issue(User user) {
        byte[] bytes = new byte[TOKEN_BYTES];
        random.nextBytes(bytes);
        String raw = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);

        RefreshToken token = new RefreshToken();
        token.setUser(user);
        token.setTokenHash(hash(raw));
        token.setExpiresAt(Instant.now().plus(properties.getJwt().getRefreshTtl()));
        repository.save(token);
        return raw;
    }

    /**
     * Validates and revokes a refresh token, returning its owner.
     *
     * @param raw raw token from the cookie
     * @return revoked token
     */
    @Transactional
    public RefreshToken consume(String raw) {
        if (raw == null || raw.isBlank()) {
            throw new InvalidRefreshTokenException("Refresh token is required.");
        }
        RefreshToken token = repository.findByTokenHash(hash(raw))
                .orElseThrow(() -> new InvalidRefreshTokenException(
                        "Invalid or expired refresh token."));
        if (token.getRevokedAt() != null || !token.getExpiresAt().isAfter(Instant.now())) {
            throw new InvalidRefreshTokenException("Invalid or expired refresh token.");
        }
        token.setRevokedAt(Instant.now());
        return repository.save(token);
    }

    /**
     * Revokes a refresh token if it exists. Logout is idempotent.
     *
     * @param raw raw token from the cookie
     */
    @Transactional
    public void revoke(String raw) {
        if (raw == null || raw.isBlank()) {
            return;
        }
        repository.findByTokenHash(hash(raw)).ifPresent(token -> {
            if (token.getRevokedAt() == null) {
                token.setRevokedAt(Instant.now());
                repository.save(token);
            }
        });
    }

    /**
     * Hashes a raw token with SHA-256 and returns lowercase hex.
     *
     * @param raw raw token
     * @return hash
     */
    public static String hash(String raw) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            return HexFormat.of().formatHex(
                    digest.digest(raw.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException impossible) {
            throw new IllegalStateException("SHA-256 is not available.", impossible);
        }
    }
}
