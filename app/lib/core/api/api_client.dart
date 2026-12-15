import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../storage/session_store.dart';
import '../utils/uuid.dart';
import 'api_exception.dart';
import 'http_client_factory_io.dart'
    if (dart.library.js_interop) 'http_client_factory_web.dart';

/// JSON API client that attaches the stored bearer token, propagates X-Request-Id,
/// handles single-flight access-token refresh on 401, and maps the backend error envelope.
class ApiClient {
  ApiClient({
    required this.baseUrl,
    required this.sessionStore,
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? createPlatformHttpClient();

  final Uri baseUrl;
  final SessionStore sessionStore;
  final http.Client _httpClient;

  Future<bool>? _refreshInFlight;

  Uri get configuredBaseUrl => baseUrl;

  Future<dynamic> get(String path, {Map<String, String>? query}) {
    return _send('GET', path, query: query);
  }

  Future<dynamic> post(
    String path, {
    Object? body,
    Map<String, String>? query,
  }) {
    return _send('POST', path, body: body, query: query);
  }

  Future<dynamic> put(String path, {Object? body, Map<String, String>? query}) {
    return _send('PUT', path, body: body, query: query);
  }

  Future<dynamic> delete(String path, {Map<String, String>? query}) {
    return _send('DELETE', path, query: query);
  }

  void close() => _httpClient.close();

  Future<dynamic> _send(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    bool retried = false,
  }) async {
    final session = await sessionStore.read();
    final uri = baseUrl.resolve(path).replace(queryParameters: query);
    final isAuthRefreshOrLogout =
        path == '/api/v1/auth/refresh' || path == '/api/v1/auth/logout';

    final headers = <String, String>{
      'Accept': 'application/json',
      'X-Request-Id': generateUuidV4(),
      if (body != null) 'Content-Type': 'application/json',
      if (session != null &&
          path != '/api/v1/auth/login' &&
          path != '/api/v1/auth/refresh')
        'Authorization': 'Bearer ${session.accessToken}',
      if (!kIsWeb &&
          isAuthRefreshOrLogout &&
          session?.refreshToken != null &&
          session!.refreshToken!.isNotEmpty)
        'Cookie': 'refresh_token=${session.refreshToken}',
    };

    final request = http.Request(method, uri)..headers.addAll(headers);
    if (body != null) {
      request.body = jsonEncode(body);
    }

    final response = await _httpClient
        .send(request)
        .then(http.Response.fromStream);

    if (!kIsWeb &&
        (path == '/api/v1/auth/login' || path == '/api/v1/auth/refresh')) {
      final refreshCookie = _extractRefreshToken(response.headers);
      if (refreshCookie != null &&
          response.statusCode >= 200 &&
          response.statusCode < 300) {
        final decoded = _decode(response);
        if (decoded is Map<String, dynamic>) {
          final accessToken = decoded['access_token'] as String?;
          if (accessToken != null && accessToken.isNotEmpty) {
            final current = await sessionStore.read();
            await sessionStore.write(
              StoredSession(
                accessToken: accessToken,
                refreshToken: refreshCookie,
                user:
                    (decoded['user'] as Map?)?.cast<String, dynamic>() ??
                    current?.user,
                lastAuthenticatedAt:
                    current?.lastAuthenticatedAt ?? DateTime.now(),
              ),
            );
          }
        }
        return decoded;
      }
    }

    if (response.statusCode == 401 &&
        !retried &&
        path != '/api/v1/auth/login' &&
        path != '/api/v1/auth/refresh') {
      final refreshed = await _refreshSession();
      if (refreshed) {
        return _send(method, path, body: body, query: query, retried: true);
      }
    }

    final decoded = _decode(response);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }

    final error = decoded is Map<String, dynamic>
        ? decoded
        : const <String, dynamic>{};
    final fieldErrors =
        (error['field_errors'] as List?)
            ?.map((item) => (item as Map).cast<String, dynamic>())
            .toList() ??
        const <Map<String, dynamic>>[];
    throw ApiException(
      statusCode: response.statusCode,
      code: error['error_code'] as String? ?? 'HTTP_${response.statusCode}',
      message: error['message'] as String? ?? 'La requête a échoué.',
      fieldErrors: fieldErrors,
    );
  }

  Future<bool> _refreshSession() {
    final existing = _refreshInFlight;
    if (existing != null) {
      return existing;
    }
    final future = _performRefresh().whenComplete(() {
      _refreshInFlight = null;
    });
    _refreshInFlight = future;
    return future;
  }

  Future<bool> _performRefresh() async {
    try {
      final session = await sessionStore.read();
      if (!kIsWeb &&
          (session?.refreshToken == null || session!.refreshToken!.isEmpty)) {
        return false;
      }
      final uri = baseUrl.resolve('/api/v1/auth/refresh');
      final headers = <String, String>{
        'Accept': 'application/json',
        'X-Request-Id': generateUuidV4(),
        if (!kIsWeb && session?.refreshToken != null)
          'Cookie': 'refresh_token=${session!.refreshToken}',
      };
      final request = http.Request('POST', uri)..headers.addAll(headers);
      final response = await _httpClient
          .send(request)
          .then(http.Response.fromStream);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return false;
      }
      final decoded = _decode(response);
      if (decoded is! Map<String, dynamic>) {
        return false;
      }
      final accessToken = decoded['access_token'] as String?;
      if (accessToken == null || accessToken.isEmpty) {
        return false;
      }
      final rotatedCookie = kIsWeb
          ? null
          : _extractRefreshToken(response.headers) ?? session?.refreshToken;
      await sessionStore.write(
        StoredSession(
          accessToken: accessToken,
          refreshToken: rotatedCookie,
          user:
              (decoded['user'] as Map?)?.cast<String, dynamic>() ??
              session?.user,
          lastAuthenticatedAt: session?.lastAuthenticatedAt ?? DateTime.now(),
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  String? _extractRefreshToken(Map<String, String> headers) {
    final setCookie = headers['set-cookie'];
    if (setCookie == null || setCookie.isEmpty) {
      return null;
    }
    final match = RegExp(r'(?:^|,\s*|\s)refresh_token=([^;,\s]+)')
        .firstMatch(setCookie);
    final value = match?.group(1);
    if (value == null || value.isEmpty) {
      return null;
    }
    return value;
  }

  dynamic _decode(http.Response response) {
    if (response.bodyBytes.isEmpty) {
      return null;
    }
    final text = utf8.decode(response.bodyBytes);
    if (text.trim().isEmpty) {
      return null;
    }
    try {
      return jsonDecode(text);
    } on FormatException {
      return text;
    }
  }
}
