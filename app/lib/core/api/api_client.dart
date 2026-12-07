import 'dart:convert';

import 'package:http/http.dart' as http;

import '../storage/session_store.dart';
import 'api_exception.dart';

/// JSON API client that attaches the stored bearer token and maps the backend error envelope.
class ApiClient {
  ApiClient({
    required this.baseUrl,
    required this.sessionStore,
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client();

  final Uri baseUrl;
  final SessionStore sessionStore;
  final http.Client _httpClient;

  Uri get configuredBaseUrl => baseUrl;

  Future<dynamic> get(String path, {Map<String, String>? query}) {
    return _send('GET', path, query: query);
  }

  Future<dynamic> post(String path, {Object? body, Map<String, String>? query}) {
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
  }) async {
    final session = await sessionStore.read();
    final uri = baseUrl.resolve(path).replace(queryParameters: query);
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (session != null) 'Authorization': 'Bearer ${session.accessToken}',
    };

    final request = http.Request(method, uri)..headers.addAll(headers);
    if (body != null) {
      request.body = jsonEncode(body);
    }

    final response = await _httpClient.send(request).then(http.Response.fromStream);
    final decoded = _decode(response);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }

    final error = decoded is Map<String, dynamic> ? decoded : const <String, dynamic>{};
    final fieldErrors = (error['field_errors'] as List?)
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
