/// Compile-time app configuration supplied via `--dart-define` or
/// `--dart-define-from-file=secrets/dart_defines.json`.
///
/// For local/personal builds, `TRACKLY_GOOGLE_CLIENT_ID` and
/// `TRACKLY_GOOGLE_CLIENT_SECRET` can be passed at build time.
/// For Option B public distribution, pass `TRACKLY_GOOGLE_CLIENT_ID` and
/// `TRACKLY_OAUTH_PROXY_URL` and omit `TRACKLY_GOOGLE_CLIENT_SECRET` so no
/// client secret ships inside downloadable app binaries.
class AppOAuthConfig {
  static const String defaultGoogleClientId =
      String.fromEnvironment('TRACKLY_GOOGLE_CLIENT_ID');
  static const String defaultGoogleClientSecret =
      String.fromEnvironment('TRACKLY_GOOGLE_CLIENT_SECRET');
  static const String oauthTokenProxyUrl =
      String.fromEnvironment('TRACKLY_OAUTH_PROXY_URL');
  static const String privacyPolicyUrl = String.fromEnvironment(
    'TRACKLY_PRIVACY_URL',
  );
  static const String termsOfServiceUrl = String.fromEnvironment(
    'TRACKLY_TERMS_URL',
  );

  static bool get hasBundledCredentials =>
      defaultGoogleClientId.trim().isNotEmpty;

  static bool get hasOAuthTokenProxy => oauthTokenProxyUrl.trim().isNotEmpty;

  /// Resolves the Google token endpoint or Option B HTTPS auth broker proxy.
  static Uri resolveTokenEndpoint([String? proxyUrlOverride]) {
    final raw = (proxyUrlOverride ?? oauthTokenProxyUrl).trim();
    if (raw.isEmpty) {
      return Uri.https('oauth2.googleapis.com', '/token');
    }
    final parsed = Uri.parse(raw);
    final isLocalhost =
        parsed.host == '127.0.0.1' || parsed.host == 'localhost';
    if (parsed.scheme != 'https' && !(parsed.scheme == 'http' && isLocalhost)) {
      throw ArgumentError(
        'TRACKLY_OAUTH_PROXY_URL must use https:// (got "$raw").',
      );
    }
    return parsed;
  }
}
