import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:syncpos_app/core/api/api_client.dart';
import 'package:syncpos_app/core/api/api_exception.dart';
import 'package:syncpos_app/core/storage/session_store.dart';

void main() {
  test('attaches the bearer token and decodes JSON', () async {
    final store = _FakeSessionStore(
      const StoredSession(accessToken: 'token-123'),
    );
    late http.Request captured;
    final client = ApiClient(
      baseUrl: Uri.parse('http://localhost:8080'),
      sessionStore: store,
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({'items': []}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final result = await client.get('/api/v1/products');

    expect(result, {'items': []});
    expect(
      captured.headers.entries
          .firstWhere((entry) => entry.key.toLowerCase() == 'authorization')
          .value,
      'Bearer token-123',
    );
  });

  test('maps the backend error envelope', () async {
    final client = ApiClient(
      baseUrl: Uri.parse('http://localhost:8080'),
      sessionStore: _FakeSessionStore(null),
      httpClient: MockClient((request) async {
        return http.Response(
          jsonEncode({
            'error_code': 'DUPLICATE_BARCODE',
            'message': 'A product with this barcode already exists.',
            'field_errors': [
              {'field': 'barcode', 'message': 'already used'},
            ],
          }),
          409,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    await expectLater(
      client.post('/api/v1/products', body: {'barcode': '123'}),
      throwsA(
        isA<ApiException>()
            .having((error) => error.statusCode, 'status', 409)
            .having((error) => error.code, 'code', 'DUPLICATE_BARCODE')
            .having((error) => error.fieldErrors, 'field errors', hasLength(1)),
      ),
    );
  });
}

class _FakeSessionStore implements SessionStore {
  _FakeSessionStore(this.session);

  StoredSession? session;

  @override
  Future<StoredSession?> read() async => session;

  @override
  Future<void> write(StoredSession session) async {
    this.session = session;
  }

  @override
  Future<void> clear() async {
    session = null;
  }
}
