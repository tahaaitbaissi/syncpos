import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../utils/uuid.dart';

/// Actual reachability state of the SyncPOS backend.
enum BackendStatus { reachable, unhealthy, unreachable }

/// Probes `/actuator/health/readiness` with a short timeout to verify real backend availability.
class ServerReachability {
  ServerReachability({
    required this.baseUrl,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 3),
  }) : _httpClient = httpClient ?? http.Client();

  final Uri baseUrl;
  final http.Client _httpClient;
  final Duration timeout;

  Future<BackendStatus> check() async {
    try {
      final uri = baseUrl.resolve('/actuator/health/readiness');
      final response = await _httpClient
          .get(
            uri,
            headers: {
              'Accept': 'application/json',
              'X-Request-Id': generateUuidV4(),
            },
          )
          .timeout(timeout);
      if (response.statusCode == 200) {
        if (response.bodyBytes.isNotEmpty) {
          try {
            final decoded = jsonDecode(utf8.decode(response.bodyBytes));
            if (decoded is Map &&
                decoded['status'] != null &&
                decoded['status'] != 'UP') {
              return BackendStatus.unhealthy;
            }
          } on FormatException {
            return BackendStatus.unhealthy;
          }
        }
        return BackendStatus.reachable;
      }
      return BackendStatus.unhealthy;
    } on TimeoutException {
      return BackendStatus.unreachable;
    } catch (_) {
      return BackendStatus.unreachable;
    }
  }

  void close() => _httpClient.close();
}
