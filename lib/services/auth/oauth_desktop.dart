import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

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

String _base64UrlNoPadding(List<int> bytes) {
  return base64Url.encode(bytes).replaceAll('=', '');
}

String _generateRandomToken(int length) {
  final random = Random.secure();
  final bytes = List<int>.generate(length, (_) => random.nextInt(256));
  return _base64UrlNoPadding(bytes);
}

/// Performs Google OAuth 2.0 + PKCE using a temporary localhost HTTP callback
/// server on Windows so the user signs in cleanly in their browser.
Future<DesktopOAuthResult> signInWithGoogleDesktop({
  required String clientId,
  String? clientSecret,
  required List<String> scopes,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final redirectUri = 'http://127.0.0.1:${server.port}/callback';
  final state = _generateRandomToken(16);
  final codeVerifier = _generateRandomToken(48);
  final codeChallenge = _base64UrlNoPadding(
    sha256.convert(utf8.encode(codeVerifier)).bytes,
  );

  final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
    'client_id': clientId,
    'redirect_uri': redirectUri,
    'response_type': 'code',
    'scope': scopes.join(' '),
    'state': state,
    'code_challenge': codeChallenge,
    'code_challenge_method': 'S256',
    'access_type': 'offline',
    'prompt': 'consent',
  });

  try {
    final launched = await launchUrl(
      authUri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched) {
      throw Exception('Could not open browser for Google Sign-In.');
    }

    final completer = Completer<String>();
    late final StreamSubscription<HttpRequest> sub;
    sub = server.listen((request) async {
      if (request.uri.path != '/callback') {
        request.response
          ..statusCode = HttpStatus.notFound
          ..close();
        return;
      }
      final query = request.uri.queryParameters;
      final error = query['error'];
      final returnedState = query['state'];
      final code = query['code'];

      request.response.headers.contentType = ContentType.html;
      if (error != null || code == null || returnedState != state) {
        request.response.write(
          '<html><body style="font-family:sans-serif;padding:40px">'
          '<h2>Sign-in cancelled or failed</h2>'
          '<p>You can close this tab and return to Trackly.</p>'
          '</body></html>',
        );
        await request.response.close();
        if (!completer.isCompleted) {
          completer.completeError(
            Exception(error != null
                ? 'Google Sign-In error: $error'
                : 'Invalid sign-in callback.'),
          );
        }
      } else {
        request.response.write(
          '<html><body style="font-family:sans-serif;padding:40px">'
          '<h2>Signed in to Trackly!</h2>'
          '<p>You can close this browser tab and return to the Trackly app.</p>'
          '</body></html>',
        );
        await request.response.close();
        if (!completer.isCompleted) {
          completer.complete(code);
        }
      }
      await sub.cancel();
    });

    final code = await completer.future.timeout(
      const Duration(minutes: 3),
      onTimeout: () => throw TimeoutException('Google Sign-In timed out.'),
    );

    final tokenBody = <String, String>{
      'code': code,
      'client_id': clientId,
      'redirect_uri': redirectUri,
      'grant_type': 'authorization_code',
      'code_verifier': codeVerifier,
    };
    if (clientSecret != null && clientSecret.isNotEmpty) {
      tokenBody['client_secret'] = clientSecret;
    }

    final tokenResponse = await http.post(
      Uri.https('oauth2.googleapis.com', '/token'),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: tokenBody,
    );

    final decoded = jsonDecode(tokenResponse.body) as Map<String, dynamic>;
    if (tokenResponse.statusCode != 200) {
      throw Exception(
        decoded['error_description'] ??
            decoded['error'] ??
            'Token exchange failed (${tokenResponse.statusCode}).',
      );
    }

    final expiresIn = (decoded['expires_in'] as num?)?.toInt() ?? 3600;
    return DesktopOAuthResult(
      accessToken: decoded['access_token'] as String,
      refreshToken: decoded['refresh_token'] as String?,
      expiry: DateTime.now().toUtc().add(Duration(seconds: expiresIn - 60)),
    );
  } finally {
    await server.close(force: true);
  }
}

/// Refreshes an expired desktop access token using the stored refresh token.
Future<DesktopOAuthResult> refreshGoogleDesktopToken({
  required String clientId,
  String? clientSecret,
  required String refreshToken,
}) async {
  final body = <String, String>{
    'client_id': clientId,
    'refresh_token': refreshToken,
    'grant_type': 'refresh_token',
  };
  if (clientSecret != null && clientSecret.isNotEmpty) {
    body['client_secret'] = clientSecret;
  }

  final response = await http.post(
    Uri.https('oauth2.googleapis.com', '/token'),
    headers: {'Content-Type': 'application/x-www-form-urlencoded'},
    body: body,
  );
  final decoded = jsonDecode(response.body) as Map<String, dynamic>;
  if (response.statusCode != 200) {
    throw Exception(
      decoded['error_description'] ??
          decoded['error'] ??
          'Failed to refresh Google session.',
    );
  }

  final expiresIn = (decoded['expires_in'] as num?)?.toInt() ?? 3600;
  return DesktopOAuthResult(
    accessToken: decoded['access_token'] as String,
    refreshToken: refreshToken,
    expiry: DateTime.now().toUtc().add(Duration(seconds: expiresIn - 60)),
  );
}
