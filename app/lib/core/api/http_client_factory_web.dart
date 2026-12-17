import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

/// Creates the Flutter Web HTTP client with `withCredentials = true` so the browser
/// sends and stores `HttpOnly` refresh cookies on same-origin and CORS requests.
http.Client createPlatformHttpClient() =>
    BrowserClient()..withCredentials = true;
