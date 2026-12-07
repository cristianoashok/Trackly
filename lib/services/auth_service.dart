import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'auth/oauth_stub.dart'
    if (dart.library.io) 'auth/oauth_desktop.dart';
import 'settings_service.dart';

class GoogleUserProfile {
  final String email;
  final String name;

  const GoogleUserProfile({
    required this.email,
    required this.name,
  });
}

/// Manages Google Sign-In with read-only Gmail and Google Drive (`drive.file`)
/// permissions across Windows and Android (with clean future Web support).
class AuthService {
  static const List<String> requiredScopes = [
    'openid',
    'email',
    'profile',
    'https://www.googleapis.com/auth/gmail.readonly',
    'https://www.googleapis.com/auth/drive.file',
  ];

  final SettingsService settings;
  final http.Client _client;

  AuthService({
    required this.settings,
    http.Client? client,
  }) : _client = client ?? http.Client();

  Future<GoogleUserProfile?> restoreSignedInUser() async {
    final session = await settings.loadOAuthSession();
    if (session.accessToken == null || session.accessToken!.isEmpty) {
      return null;
    }
    return GoogleUserProfile(
      email: session.email ?? 'Signed in',
      name: session.name ?? 'Google User',
    );
  }

  /// Signs in via OAuth 2.0 + PKCE using the user's Google OAuth Client ID.
  Future<GoogleUserProfile> signIn({
    required String clientId,
    String? clientSecret,
  }) async {
    final cleanId = clientId.trim();
    if (cleanId.isEmpty) {
      throw Exception(
        'Please enter your Google OAuth Client ID in Settings first (see Setup Guide).',
      );
    }

    if (kIsWeb) {
      throw UnsupportedError(
        'Web Google Sign-In will use Google Identity Services when Web deployment is enabled.',
      );
    }

    final result = await signInWithGoogleDesktop(
      clientId: cleanId,
      clientSecret: clientSecret?.trim(),
      scopes: requiredScopes,
    );

    final profile = await _fetchUserProfile(result.accessToken);
    await settings.saveOAuthSession(
      accessToken: result.accessToken,
      refreshToken: result.refreshToken,
      expiry: result.expiry,
      email: profile.email,
      name: profile.name,
    );
    return profile;
  }

  /// Returns a fresh, valid Google access token, automatically refreshing
  /// via the stored refresh token when needed.
  Future<String?> getValidAccessToken() async {
    final session = await settings.loadOAuthSession();
    if (session.accessToken == null || session.accessToken!.isEmpty) {
      return null;
    }

    final isExpired = session.expiry == null ||
        DateTime.now().toUtc().isAfter(session.expiry!);

    if (!isExpired) {
      return session.accessToken;
    }

    if (session.refreshToken == null || session.refreshToken!.isEmpty) {
      return null;
    }

    final clientId = await settings.loadGoogleClientId();
    final clientSecret = await settings.loadGoogleClientSecret();
    if (clientId.isEmpty) return null;

    final refreshed = await refreshGoogleDesktopToken(
      clientId: clientId,
      clientSecret: clientSecret,
      refreshToken: session.refreshToken!,
    );

    await settings.saveOAuthSession(
      accessToken: refreshed.accessToken,
      refreshToken: refreshed.refreshToken,
      expiry: refreshed.expiry,
    );

    return refreshed.accessToken;
  }

  Future<void> signOut() async {
    await settings.clearOAuthSession();
  }

  Future<GoogleUserProfile> _fetchUserProfile(String accessToken) async {
    final response = await _client.get(
      Uri.https('www.googleapis.com', '/oauth2/v3/userinfo'),
      headers: {'Authorization': 'Bearer $accessToken'},
    );
    if (response.statusCode != 200) {
      return const GoogleUserProfile(email: 'Google Account', name: 'Trackly User');
    }
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    return GoogleUserProfile(
      email: decoded['email'] as String? ?? 'Google Account',
      name: decoded['name'] as String? ?? 'Trackly User',
    );
  }
}
