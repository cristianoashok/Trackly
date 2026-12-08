import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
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

class _ResumeObserver with WidgetsBindingObserver {
  final Completer<void> _completer = Completer<void>();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_completer.isCompleted) {
      _completer.complete();
    }
  }

  Future<void> waitUntilResumed({Duration timeout = const Duration(seconds: 60)}) {
    final current = WidgetsBinding.instance.lifecycleState;
    if (current == null || current == AppLifecycleState.resumed) {
      return Future.value();
    }
    debugPrint('[Trackly OAuth] Waiting for Trackly to return to foreground (state=$current)...');
    WidgetsBinding.instance.addObserver(this);
    return _completer.future
        .timeout(timeout, onTimeout: () {
          debugPrint('[Trackly OAuth] Foreground wait timed out; attempting network call anyway.');
        })
        .whenComplete(() => WidgetsBinding.instance.removeObserver(this));
  }
}

/// Posts to Google's token endpoint with brief foreground-wait + retry so
/// Android devices (e.g. Samsung One UI) don't fail DNS lookup while returning
/// from the browser tab to Trackly.
Future<http.Response> _postTokenWithRetry(Map<String, String> body) async {
  if (Platform.isAndroid) {
    await _ResumeObserver().waitUntilResumed();
    await Future<void>.delayed(const Duration(milliseconds: 350));
  }

  const maxAttempts = 4;
  for (var attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      return await http.post(
        Uri.https('oauth2.googleapis.com', '/token'),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: body,
      );
    } on SocketException catch (e) {
      if (attempt == maxAttempts) {
        throw Exception(
          'Could not reach Google to finish sign-in (${e.message}). '
          'Check Wi-Fi / mobile data (and if a VPN or firewall is blocking Trackly) and try again.',
        );
      }
      await Future<void>.delayed(Duration(milliseconds: 700 * attempt));
    } on http.ClientException catch (e) {
      if (attempt == maxAttempts) {
        throw Exception(
          'Network connection interrupted during sign-in (${e.message}). '
          'Please try again.',
        );
      }
      await Future<void>.delayed(Duration(milliseconds: 700 * attempt));
    }
  }
  throw Exception('Failed to contact Google OAuth token endpoint.');
}

/// Performs Google OAuth 2.0 + PKCE using a temporary localhost HTTP callback
/// server on Windows and Android so the user signs in cleanly in their browser.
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
    final launchMode = Platform.isAndroid
        ? LaunchMode.inAppBrowserView
        : LaunchMode.externalApplication;
    debugPrint('[Trackly OAuth] Starting PKCE flow (mode=$launchMode, redirect=$redirectUri)');
    final launched = await launchUrl(authUri, mode: launchMode);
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
        if (Platform.isAndroid) {
          request.response.write(
            '<html><head>'
            '<meta http-equiv="refresh" content="0;url=trackly://oauth-callback">'
            '</head><body style="font-family:sans-serif;padding:40px;text-align:center">'
            '<h2>Signed in to Trackly!</h2>'
            '<p>Returning to Trackly...</p>'
            '<p><a href="trackly://oauth-callback" style="font-size:18px">Tap here to return to Trackly</a></p>'
            '</body></html>',
          );
        } else {
          request.response.write(
            '<html><body style="font-family:sans-serif;padding:40px">'
            '<h2>Signed in to Trackly!</h2>'
            '<p>You can close this browser tab and return to the Trackly app.</p>'
            '</body></html>',
          );
        }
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
    debugPrint('[Trackly OAuth] Received auth code from Google callback.');

    if (Platform.isAndroid) {
      try {
        await closeInAppWebView();
      } catch (_) {}
    }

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

    debugPrint('[Trackly OAuth] Exchanging auth code for token (hasSecret=${clientSecret != null && clientSecret.isNotEmpty})...');
    final tokenResponse = await _postTokenWithRetry(tokenBody);
    debugPrint('[Trackly OAuth] Token endpoint status=${tokenResponse.statusCode}');

    final decoded = jsonDecode(tokenResponse.body) as Map<String, dynamic>;
    if (tokenResponse.statusCode != 200) {
      final errCode = decoded['error'] as String?;
      final errDesc = decoded['error_description'] as String?;
      debugPrint('[Trackly OAuth] Token error=$errCode desc=$errDesc');
      if (errCode == 'invalid_client') {
        throw Exception(
          'Google rejected your Client ID or Client Secret ($errDesc). '
          'Double-check that your Client ID ends with .apps.googleusercontent.com '
          'and your Client Secret starts with GOCSPX- from the same Desktop app credential.',
        );
      }
      throw Exception(
        errDesc ?? errCode ?? 'Token exchange failed (${tokenResponse.statusCode}).',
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

/// Refreshes an expired desktop/mobile access token using the stored refresh token.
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

  final response = await _postTokenWithRetry(body);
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
