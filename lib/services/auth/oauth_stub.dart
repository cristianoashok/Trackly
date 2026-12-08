import 'package:http/http.dart' as http;

/// Result from desktop OAuth PKCE flow.
class DesktopOAuthResult {
  final String accessToken;
  final String? refreshToken;
  final DateTime expiry;

  const DesktopOAuthResult({
    required this.accessToken,
    this.refreshToken,
    required this.expiry,
  });
}

/// Web/non-IO stub so Trackly compiles cleanly for Flutter Web.
Future<DesktopOAuthResult> signInWithGoogleDesktop({
  required String clientId,
  String? clientSecret,
  String? tokenProxyUrl,
  required List<String> scopes,
}) {
  throw UnsupportedError('Desktop OAuth loopback is only supported on desktop.');
}

Future<DesktopOAuthResult> refreshGoogleDesktopToken({
  required String clientId,
  String? clientSecret,
  String? tokenProxyUrl,
  required String refreshToken,
  http.Client? httpClient,
}) {
  throw UnsupportedError('Desktop OAuth refresh is only supported on desktop.');
}
