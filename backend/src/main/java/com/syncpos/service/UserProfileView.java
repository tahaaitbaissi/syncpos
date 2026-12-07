package com.syncpos.service;

import com.syncpos.domain.entity.User;
import com.syncpos.domain.enums.Role;

/**
 * API-safe user projection.
 */
public record UserProfileView(
        Long id,
        String username,
        String fullName,
        Role role,
        boolean active) {

    /**
     * Maps a user entity.
     *
     * @param user user entity
     * @return projection
     */
    public static UserProfileView from(User user) {
        return new UserProfileView(
                user.getId(),
                user.getUsername(),
                user.getFullName(),
                user.getRole(),
                user.isActive());
    }
}
