import 'package:http/http.dart' as http;

/// Creates the native (`dart:io`) HTTP client.
http.Client createPlatformHttpClient() => http.Client();
