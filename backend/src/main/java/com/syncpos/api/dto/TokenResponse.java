package com.syncpos.api.dto;

import com.syncpos.service.UserProfileView;

/**
 * Login/refresh response.
 */
public record TokenResponse(
        String accessToken,
        String tokenType,
        long expiresIn,
        UserProfileView user) {
}
