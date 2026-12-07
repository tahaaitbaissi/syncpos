package com.syncpos.service;

/**
 * Access token + rotating refresh token pair.
 */
public record TokenPair(
        String accessToken,
        String refreshToken,
        long expiresIn,
        UserProfileView user) {
}
