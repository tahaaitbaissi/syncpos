package com.syncpos.security;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.syncpos.api.error.ErrorResponse;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;

import java.io.IOException;

/**
 * Writes the normalized error body from the security filter chain.
 */
@Component
public class SecurityErrorWriter {

    private final ObjectMapper objectMapper;

    /**
     * Creates the writer.
     *
     * @param objectMapper JSON mapper
     */
    public SecurityErrorWriter(ObjectMapper objectMapper) {
        this.objectMapper = objectMapper;
    }

    /**
     * Writes an error response.
     *
     * @param request current request
     * @param response current response
     * @param status HTTP status
     * @param errorCode stable code
     * @param message safe message
     * @throws IOException when the response cannot be written
     */
    public void write(
            HttpServletRequest request,
            HttpServletResponse response,
            int status,
            String errorCode,
            String message) throws IOException {
        response.setStatus(status);
        response.setContentType(MediaType.APPLICATION_JSON_VALUE);
        response.setCharacterEncoding("UTF-8");
        objectMapper.writeValue(
                response.getOutputStream(),
                ErrorResponse.of(status, errorCode, message, request.getRequestURI()));
    }
}
