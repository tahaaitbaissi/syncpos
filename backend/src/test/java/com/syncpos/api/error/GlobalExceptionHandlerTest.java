package com.syncpos.api.error;

import com.syncpos.service.DuplicateBarcodeException;
import com.syncpos.service.InsufficientStockException;
import com.syncpos.service.InvalidCredentialsException;
import jakarta.persistence.EntityNotFoundException;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import org.junit.jupiter.api.Test;
import org.springframework.core.MethodParameter;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.validation.BeanPropertyBindingResult;
import org.springframework.web.bind.MethodArgumentNotValidException;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Verifies the normalized error envelope for every status class.
 */
class GlobalExceptionHandlerTest {

    private final GlobalExceptionHandler handler = new GlobalExceptionHandler();
    private final MockHttpServletRequest request =
            new MockHttpServletRequest("GET", "/probe/error");

    @Test
    void validationErrorsHaveFieldErrors() throws Exception {
        BeanPropertyBindingResult binding = new BeanPropertyBindingResult(
                new ProbeRequest(null), "probeRequest");
        binding.rejectValue("name", "NotBlank", "must not be blank");
        MethodParameter parameter = new MethodParameter(
                ProbeHandler.class.getDeclaredMethod("handle", ProbeRequest.class), 0);
        MethodArgumentNotValidException exception =
                new MethodArgumentNotValidException(parameter, binding);

        ResponseEntity<ErrorResponse> response = handler.validation(exception, request);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.BAD_REQUEST);
        assertThat(response.getBody()).isNotNull();
        assertThat(response.getBody().errorCode()).isEqualTo("VALIDATION_ERROR");
        assertThat(response.getBody().fieldErrors())
                .extracting(FieldErrorResponse::field)
                .containsExactly("name");
    }

    @Test
    void unauthorizedIs401() {
        ResponseEntity<ErrorResponse> response = handler.unauthorized(
                new InvalidCredentialsException("Invalid username or password."), request);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.UNAUTHORIZED);
        assertThat(response.getBody()).isNotNull();
        assertThat(response.getBody().errorCode()).isEqualTo("UNAUTHORIZED");
    }

    @Test
    void forbiddenIs403() {
        ResponseEntity<ErrorResponse> response = handler.forbidden(
                new AccessDeniedException("denied"), request);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.FORBIDDEN);
        assertThat(response.getBody()).isNotNull();
        assertThat(response.getBody().errorCode()).isEqualTo("FORBIDDEN");
    }

    @Test
    void notFoundIs404() {
        ResponseEntity<ErrorResponse> response = handler.notFound(
                new EntityNotFoundException("missing"), request);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.NOT_FOUND);
        assertThat(response.getBody()).isNotNull();
        assertThat(response.getBody().errorCode()).isEqualTo("NOT_FOUND");
    }

    @Test
    void duplicateIs409() {
        ResponseEntity<ErrorResponse> response = handler.business(
                new DuplicateBarcodeException("duplicate"), request);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.CONFLICT);
        assertThat(response.getBody()).isNotNull();
        assertThat(response.getBody().errorCode()).isEqualTo("DUPLICATE_BARCODE");
    }

    @Test
    void insufficientStockIs422() {
        ResponseEntity<ErrorResponse> response = handler.business(
                new InsufficientStockException("stock"), request);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.UNPROCESSABLE_ENTITY);
        assertThat(response.getBody()).isNotNull();
        assertThat(response.getBody().errorCode()).isEqualTo("INSUFFICIENT_STOCK");
    }

    @Test
    void unexpectedIs500WithoutInternals() {
        ResponseEntity<ErrorResponse> response = handler.unexpected(
                new IllegalStateException("boom"), request);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.INTERNAL_SERVER_ERROR);
        assertThat(response.getBody()).isNotNull();
        assertThat(response.getBody().errorCode()).isEqualTo("INTERNAL_ERROR");
        assertThat(response.getBody().message()).doesNotContain("boom");
    }

    interface ProbeHandler {
        void handle(@Valid ProbeRequest request);
    }

    record ProbeRequest(@NotBlank String name) {
    }
}
