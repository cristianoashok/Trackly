/// Compile-time app configuration supplied via `--dart-define` or
/// `--dart-define-from-file=secrets/dart_defines.json`.
///
/// Trackly signs in with a Google "Desktop app" OAuth client and PKCE, and
/// exchanges tokens directly with Google (no server of our own in between).
/// Google treats the client secret of an installed/desktop app as
/// non-confidential, so `TRACKLY_GOOGLE_CLIENT_SECRET` may ship in builds;
/// PKCE is what protects the sign-in.
class AppOAuthConfig {
  static const String defaultGoogleClientId =
      String.fromEnvironment('TRACKLY_GOOGLE_CLIENT_ID');
  static const String defaultGoogleClientSecret =
      String.fromEnvironment('TRACKLY_GOOGLE_CLIENT_SECRET');
  static const String privacyPolicyUrl = String.fromEnvironment(
    'TRACKLY_PRIVACY_URL',
  );
  static const String termsOfServiceUrl = String.fromEnvironment(
    'TRACKLY_TERMS_URL',
  );

  static bool get hasBundledCredentials =>
      defaultGoogleClientId.trim().isNotEmpty;

  /// Google's OAuth 2.0 token endpoint.
  static final Uri tokenEndpoint = Uri.https('oauth2.googleapis.com', '/token');
}
