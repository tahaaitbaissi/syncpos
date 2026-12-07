package com.syncpos.service;

import com.syncpos.domain.entity.RefreshToken;
import com.syncpos.domain.entity.User;
import com.syncpos.repository.UserRepository;
import com.syncpos.security.JwtService;
import com.syncpos.security.UserPrincipal;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Login, refresh, logout and profile use cases.
 */
@Service
public class AuthService {

    /** A valid BCrypt hash used to keep unknown-user timing close to a real check. */
    private static final String DUMMY_HASH =
            "$2b$12$NFTtMJyPZUpcpp10As92sOxNRTCvzOqxuCbJ5yrKFbavMR6bfanFK";

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final JwtService jwtService;
    private final RefreshTokenService refreshTokenService;

    /**
     * Creates the auth service.
     *
     * @param userRepository user repository
     * @param passwordEncoder BCrypt encoder
     * @param jwtService access-token service
     * @param refreshTokenService refresh-token service
     */
    public AuthService(
            UserRepository userRepository,
            PasswordEncoder passwordEncoder,
            JwtService jwtService,
            RefreshTokenService refreshTokenService) {
        this.userRepository = userRepository;
        this.passwordEncoder = passwordEncoder;
        this.jwtService = jwtService;
        this.refreshTokenService = refreshTokenService;
    }

    /**
     * Authenticates an active user and issues a token pair.
     *
     * @param username username
     * @param password raw password
     * @return token pair
     */
    @Transactional
    public TokenPair login(String username, String password) {
        String normalised = username == null ? "" : username.trim();
        User user = userRepository.findByUsernameIgnoreCaseAndActiveTrue(normalised).orElse(null);
        if (user == null) {
            // Keep the unknown-user path close to a real BCrypt check.
            passwordEncoder.matches(password, DUMMY_HASH);
            throw new InvalidCredentialsException("Invalid username or password.");
        }
        if (!passwordEncoder.matches(password, user.getPasswordHash())) {
            throw new InvalidCredentialsException("Invalid username or password.");
        }
        return issuePair(user);
    }

    /**
     * Rotates a refresh token and issues a new token pair.
     *
     * @param rawRefreshToken raw token from the cookie
     * @return token pair
     */
    @Transactional
    public TokenPair refresh(String rawRefreshToken) {
        RefreshToken token = refreshTokenService.consume(rawRefreshToken);
        User user = userRepository.findById(token.getUser().getId())
                .filter(User::isActive)
                .orElseThrow(() -> new InvalidRefreshTokenException(
                        "The user can no longer refresh this session."));
        return issuePair(user);
    }

    /**
     * Revokes a refresh token.
     *
     * @param rawRefreshToken raw token from the cookie
     */
    @Transactional
    public void logout(String rawRefreshToken) {
        refreshTokenService.revoke(rawRefreshToken);
    }

    /**
     * Returns the authenticated user's profile.
     *
     * @param principal authenticated principal
     * @return profile
     */
    @Transactional(readOnly = true)
    public UserProfileView me(UserPrincipal principal) {
        User user = userRepository.findById(principal.id())
                .filter(User::isActive)
                .orElseThrow(() -> new InvalidCredentialsException("User is not active."));
        return UserProfileView.from(user);
    }

    private TokenPair issuePair(User user) {
        String accessToken = jwtService.createAccessToken(user);
        String refreshToken = refreshTokenService.issue(user);
        return new TokenPair(
                accessToken,
                refreshToken,
                jwtService.accessTokenSeconds(),
                UserProfileView.from(user));
    }
}
