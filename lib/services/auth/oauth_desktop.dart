import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_oauth_config.dart';
import '../app_logger.dart';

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
    AppLogger.instance.info(
      LogCategory.oauth,
      'AppLifecycleState changed -> $state',
      verboseOnly: true,
    );
    if (state == AppLifecycleState.resumed && !_completer.isCompleted) {
      _completer.complete();
    }
  }

  Future<void> waitUntilResumed({Duration timeout = const Duration(seconds: 60)}) {
    final current = WidgetsBinding.instance.lifecycleState;
    if (current == null || current == AppLifecycleState.resumed) {
      return Future.value();
    }
    AppLogger.instance.info(
      LogCategory.oauth,
      'Waiting for Trackly to return to foreground (current=$current)...',
      verboseOnly: true,
    );
    WidgetsBinding.instance.addObserver(this);
    return _completer.future
        .timeout(timeout, onTimeout: () {
          AppLogger.instance.warn(
            LogCategory.oauth,
            'Foreground wait timed out after ${timeout.inSeconds}s; attempting token call.',
          );
        })
        .whenComplete(() => WidgetsBinding.instance.removeObserver(this));
  }
}

const _keepAlive = MethodChannel('trackly/signin_keepalive');

/// Android only: keeps Trackly from being frozen while the sign-in browser is
/// in front, so the loopback server below can answer Google's redirect.
Future<void> _setSignInKeepAlive(bool on) async {
  if (!Platform.isAndroid) return;
  try {
    await _keepAlive.invokeMethod<void>(on ? 'start' : 'stop');
  } catch (e) {
    AppLogger.instance.warn(LogCategory.oauth, 'Sign-in keep-alive ${on ? 'start' : 'stop'} failed: $e');
  }
}

/// Posts to Google's token endpoint (or the Option B HTTPS auth broker) with
/// brief foreground-wait + retry so Android devices don't fail DNS lookup while
/// returning from the browser tab to Trackly.
Future<http.Response> _postTokenWithRetry(
  Map<String, String> body, {
  String? tokenProxyUrl,
  http.Client? httpClient,
}) async {
  if (Platform.isAndroid) {
    await _ResumeObserver().waitUntilResumed();
    await Future<void>.delayed(const Duration(milliseconds: 350));
  }

  final endpoint = AppOAuthConfig.resolveTokenEndpoint(tokenProxyUrl);
  final ownsClient = httpClient == null;
  final client = httpClient ?? http.Client();

  try {
    const maxAttempts = 4;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        AppLogger.instance.info(
          LogCategory.oauth,
          'POST ${endpoint.host}${endpoint.path} (attempt $attempt/$maxAttempts)',
          verboseOnly: true,
        );
        return await client.post(
          endpoint,
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: body,
        );
      } on SocketException catch (e) {
        AppLogger.instance.warn(
          LogCategory.oauth,
          'SocketException on attempt $attempt: ${e.message} (osError=${e.osError})',
        );
        if (attempt == maxAttempts) {
          throw Exception(
            'Could not reach Google to finish sign-in (${e.message}). '
            'Check Wi-Fi / mobile data (and if a VPN or firewall is blocking Trackly) and try again.',
          );
        }
        await Future<void>.delayed(Duration(milliseconds: 700 * attempt));
      } on http.ClientException catch (e) {
        AppLogger.instance.warn(
          LogCategory.oauth,
          'ClientException on attempt $attempt: ${e.message}',
        );
        if (attempt == maxAttempts) {
          throw Exception(
            'Network connection interrupted during sign-in (${e.message}). '
            'Please try again.',
          );
        }
        await Future<void>.delayed(Duration(milliseconds: 700 * attempt));
      }
    }
  } finally {
    if (ownsClient) {
      client.close();
    }
  }
  throw Exception('Failed to contact OAuth token endpoint.');
}

/// Performs Google OAuth 2.0 + PKCE using a temporary localhost HTTP callback
/// server on Windows and Android so the user signs in cleanly in their browser.
Future<DesktopOAuthResult> signInWithGoogleDesktop({
  required String clientId,
  String? clientSecret,
  String? tokenProxyUrl,
  required List<String> scopes,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final redirectUri = 'http://127.0.0.1:${server.port}/callback';
  final state = _generateRandomToken(16);
  final codeVerifier = _generateRandomToken(48);
  final codeChallenge = _base64UrlNoPadding(
    sha256.convert(utf8.encode(codeVerifier)).bytes,
  );

  AppLogger.instance.info(
    LogCategory.oauth,
    'OAuth config: platform=${Platform.operatingSystem}, '
    'clientId=${AppLogger.describeClientId(clientId)}, '
    'clientSecret=${AppLogger.describeSecret(clientSecret)}, '
    'redirectUri=$redirectUri',
    verboseOnly: true,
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
    AppLogger.instance.info(
      LogCategory.oauth,
      'Launching Google consent browser (mode=$launchMode)...',
    );
    await _setSignInKeepAlive(true);
    final launched = await launchUrl(authUri, mode: launchMode);
    if (!launched) {
      throw Exception('Could not open browser for Google Sign-In.');
    }

    final completer = Completer<String>();
    late final StreamSubscription<HttpRequest> sub;
    sub = server.listen((request) async {
      AppLogger.instance.info(
        LogCategory.oauth,
        'Loopback HTTP request: ${request.method} ${request.uri.path}',
        verboseOnly: true,
      );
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
        AppLogger.instance.warn(
          LogCategory.oauth,
          'Callback failed: error=$error hasCode=${code != null} stateMatch=${returnedState == state}',
        );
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
    AppLogger.instance.info(
      LogCategory.oauth,
      'Received auth code (len=${code.length}).',
    );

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
    final hasProxy =
        (tokenProxyUrl ?? AppOAuthConfig.oauthTokenProxyUrl).trim().isNotEmpty;
    if (!hasProxy && clientSecret != null && clientSecret.isNotEmpty) {
      tokenBody['client_secret'] = clientSecret;
    }

    final tokenResponse = await _postTokenWithRetry(
      tokenBody,
      tokenProxyUrl: tokenProxyUrl,
    );
    AppLogger.instance.info(
      LogCategory.oauth,
      'Token endpoint HTTP status=${tokenResponse.statusCode}',
    );

    final decoded = jsonDecode(tokenResponse.body) as Map<String, dynamic>;
    if (tokenResponse.statusCode != 200) {
      final errCode = decoded['error'] as String?;
      final errDesc = decoded['error_description'] as String?;
      AppLogger.instance.error(
        LogCategory.oauth,
        'Token exchange failed: status=${tokenResponse.statusCode} '
        'error=$errCode desc=$errDesc body=${tokenResponse.body}',
      );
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
    AppLogger.instance.info(
      LogCategory.oauth,
      'Token exchange succeeded (expiresIn=${expiresIn}s, '
      'hasRefreshToken=${decoded['refresh_token'] != null}).',
    );
    return DesktopOAuthResult(
      accessToken: decoded['access_token'] as String,
      refreshToken: decoded['refresh_token'] as String?,
      expiry: DateTime.now().toUtc().add(Duration(seconds: expiresIn - 60)),
    );
  } finally {
    await _setSignInKeepAlive(false);
    await server.close(force: true);
  }
}

/// Refreshes an expired desktop/mobile access token using the stored refresh token.
Future<DesktopOAuthResult> refreshGoogleDesktopToken({
  required String clientId,
  String? clientSecret,
  String? tokenProxyUrl,
  required String refreshToken,
  http.Client? httpClient,
}) async {
  AppLogger.instance.info(
    LogCategory.oauth,
    'Refreshing access token for clientId=${AppLogger.describeClientId(clientId)}...',
    verboseOnly: true,
  );
  final body = <String, String>{
    'client_id': clientId,
    'refresh_token': refreshToken,
    'grant_type': 'refresh_token',
  };
  final hasProxy =
      (tokenProxyUrl ?? AppOAuthConfig.oauthTokenProxyUrl).trim().isNotEmpty;
  if (!hasProxy && clientSecret != null && clientSecret.isNotEmpty) {
    body['client_secret'] = clientSecret;
  }

  final response = await _postTokenWithRetry(
    body,
    tokenProxyUrl: tokenProxyUrl,
    httpClient: httpClient,
  );
  final decoded = jsonDecode(response.body) as Map<String, dynamic>;
  if (response.statusCode != 200) {
    AppLogger.instance.error(
      LogCategory.oauth,
      'Refresh token failed (${response.statusCode}): ${response.body}',
    );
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
