/// Compile-time app OAuth credentials supplied via `--dart-define` or
/// `--dart-define-from-file=secrets/dart_defines.json`.
///
/// Real credentials are kept out of source control and never displayed in the UI.
class AppOAuthConfig {
  static const String defaultGoogleClientId =
      String.fromEnvironment('TRACKLY_GOOGLE_CLIENT_ID');
  static const String defaultGoogleClientSecret =
      String.fromEnvironment('TRACKLY_GOOGLE_CLIENT_SECRET');

  static bool get hasBundledCredentials =>
      defaultGoogleClientId.trim().isNotEmpty;
}
