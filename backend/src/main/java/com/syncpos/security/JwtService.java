package com.syncpos.security;

import com.syncpos.config.SyncPosProperties;
import com.syncpos.domain.entity.User;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.springframework.stereotype.Service;

import javax.crypto.SecretKey;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Date;

/**
 * Issues and validates short-lived access tokens.
 */
@Service
public class JwtService {

    private final SyncPosProperties properties;
    private final SecretKey key;

    /**
     * Creates the JWT service.
     *
     * @param properties application configuration
     */
    public JwtService(SyncPosProperties properties) {
        this.properties = properties;
        this.key = Keys.hmacShaKeyFor(
                properties.getJwt().getSecret().getBytes(StandardCharsets.UTF_8));
    }

    /**
     * Creates an access token for a user.
     *
     * @param user authenticated user
     * @return signed JWT
     */
    public String createAccessToken(User user) {
        Instant now = Instant.now();
        Instant expiry = now.plus(properties.getJwt().getAccessTtl());
        return Jwts.builder()
                .subject(String.valueOf(user.getId()))
                .claim("username", user.getUsername())
                .claim("role", user.getRole().name())
                .issuedAt(Date.from(now))
                .expiration(Date.from(expiry))
                .signWith(key)
                .compact();
    }

    /**
     * Parses and validates an access token.
     *
     * @param token raw JWT
     * @return authenticated principal
     */
    public UserPrincipal parse(String token) {
        Claims claims = Jwts.parser()
                .verifyWith(key)
                .build()
                .parseSignedClaims(token)
                .getPayload();
        return new UserPrincipal(
                Long.valueOf(claims.getSubject()),
                claims.get("username", String.class),
                com.syncpos.domain.enums.Role.valueOf(claims.get("role", String.class)));
    }

    /**
     * Returns the access-token lifetime in seconds.
     *
     * @return lifetime in seconds
     */
    public long accessTokenSeconds() {
        return properties.getJwt().getAccessTtl().toSeconds();
    }
}
