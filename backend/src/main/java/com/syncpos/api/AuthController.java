package com.syncpos.api;

import com.syncpos.api.dto.LoginRequest;
import com.syncpos.api.dto.TokenResponse;
import com.syncpos.config.SyncPosProperties;
import com.syncpos.security.UserPrincipal;
import com.syncpos.service.AuthService;
import com.syncpos.service.TokenPair;
import com.syncpos.service.UserProfileView;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.http.HttpHeaders;
import org.springframework.http.ResponseCookie;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.CookieValue;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * Authentication endpoints.
 */
@Tag(name = "Auth", description = "JWT login, refresh, logout and profile")
@RestController
@RequestMapping("/api/v1/auth")
public class AuthController {

    private final AuthService authService;
    private final SyncPosProperties properties;

    /**
     * Creates the controller.
     *
     * @param authService auth service
     * @param properties application configuration
     */
    public AuthController(AuthService authService, SyncPosProperties properties) {
        this.authService = authService;
        this.properties = properties;
    }

    /**
     * Authenticates a user and sets the refresh cookie.
     *
     * @param request login payload
     * @return access token and profile
     */
    @PostMapping("/login")
    public ResponseEntity<TokenResponse> login(@Valid @RequestBody LoginRequest request) {
        TokenPair pair = authService.login(request.username(), request.password());
        return ResponseEntity.ok()
                .header(HttpHeaders.SET_COOKIE, refreshCookie(pair.refreshToken()).toString())
                .body(response(pair));
    }

    /**
     * Rotates the refresh cookie.
     *
     * @param refreshToken raw refresh token from the cookie
     * @return new access token and profile
     */
    @PostMapping("/refresh")
    public ResponseEntity<TokenResponse> refresh(
            @CookieValue(name = "refresh_token", required = false) String refreshToken) {
        TokenPair pair = authService.refresh(refreshToken);
        return ResponseEntity.ok()
                .header(HttpHeaders.SET_COOKIE, refreshCookie(pair.refreshToken()).toString())
                .body(response(pair));
    }

    /**
     * Revokes the refresh token and clears the cookie.
     *
     * @param refreshToken raw refresh token from the cookie
     * @return 204
     */
    @PostMapping("/logout")
    public ResponseEntity<Void> logout(
            @CookieValue(name = "refresh_token", required = false) String refreshToken) {
        authService.logout(refreshToken);
        return ResponseEntity.noContent()
                .header(HttpHeaders.SET_COOKIE, clearCookie().toString())
                .build();
    }

    /**
     * Returns the authenticated profile.
     *
     * @param principal authenticated principal
     * @return profile
     */
    @GetMapping("/me")
    public UserProfileView me(@AuthenticationPrincipal UserPrincipal principal) {
        return authService.me(principal);
    }

    private TokenResponse response(TokenPair pair) {
        return new TokenResponse(pair.accessToken(), "Bearer", pair.expiresIn(), pair.user());
    }

    private ResponseCookie refreshCookie(String token) {
        return ResponseCookie.from("refresh_token", token)
                .httpOnly(true)
                .secure(properties.getAuth().isCookieSecure())
                .sameSite("Strict")
                .path("/api/v1/auth")
                .maxAge(properties.getJwt().getRefreshTtl())
                .build();
    }

    private ResponseCookie clearCookie() {
        return ResponseCookie.from("refresh_token", "")
                .httpOnly(true)
                .secure(properties.getAuth().isCookieSecure())
                .sameSite("Strict")
                .path("/api/v1/auth")
                .maxAge(0)
                .build();
    }
}
