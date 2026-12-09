import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trackly/config/app_oauth_config.dart';
import 'package:trackly/models/ai_provider.dart';
import 'package:trackly/models/app_data.dart';
import 'package:trackly/models/job_application.dart';
import 'package:trackly/services/app_logger.dart';
import 'package:trackly/services/auth/oauth_desktop.dart';
import 'package:trackly/services/auth_service.dart';
import 'package:trackly/services/settings_service.dart';
import 'package:trackly/state/trackly_controller.dart';
import 'package:trackly/ui/screens/home_screen.dart';
import 'package:trackly/ui/screens/logs_screen.dart';
import 'package:trackly/ui/screens/settings_screen.dart';

class _InMemorySettingsService extends SettingsService {
  TracklyCloudData _cloudData = TracklyCloudData.empty();
  String _clientId = '';
  String _clientSecret = '';
  AiProviderType _provider = AiProviderType.gemini;
  final Map<AiProviderType, String> _keys = {};
  String _copilotEndpoint = '';

  @override
  Future<TracklyCloudData> loadCloudData() async => _cloudData;

  @override
  Future<void> saveCloudData(TracklyCloudData data) async => _cloudData = data;

  @override
  Future<AiProviderType> loadSelectedAiProvider() async => _provider;

  @override
  Future<void> saveSelectedAiProvider(AiProviderType provider) async =>
      _provider = provider;

  @override
  Future<String> loadApiKey(AiProviderType provider) async =>
      _keys[provider] ?? '';

  @override
  Future<void> saveApiKey(AiProviderType provider, String key) async =>
      _keys[provider] = key.trim();

  @override
  Future<String> loadCopilotEndpoint() async => _copilotEndpoint;

  @override
  Future<void> saveCopilotEndpoint(String endpoint) async =>
      _copilotEndpoint = endpoint.trim();

  @override
  Future<String> loadGoogleClientId() async => _clientId;

  @override
  Future<void> saveGoogleClientId(String clientId) async =>
      _clientId = clientId.trim();

  @override
  Future<String> loadGoogleClientSecret() async => _clientSecret;

  @override
  Future<void> saveGoogleClientSecret(String clientSecret) async =>
      _clientSecret = clientSecret.trim();
}

void main() {
  testWidgets('HomeScreen renders Trackly header and empty welcome actions',
      (WidgetTester tester) async {
    final controller = TracklyController(settings: _InMemorySettingsService())
      ..isInitialized = true;

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(controller: controller),
      ),
    );

    expect(find.text('Trackly'), findsOneWidget);
    expect(find.text('Welcome to Trackly'), findsOneWidget);
    expect(find.text('Scan Emails'), findsOneWidget);
    expect(find.text('Add Job'), findsOneWidget);
  });

  testWidgets('HomeScreen displays jobs and filters by status',
      (WidgetTester tester) async {
    final now = DateTime(2026, 12, 7);
    final controller = TracklyController(settings: _InMemorySettingsService())
      ..isInitialized = true
      ..data = TracklyController().data.copyWith(
        jobs: [
          JobApplication(
            id: '1',
            company: 'Stripe',
            role: 'Operations Analyst',
            status: JobStatus.interview,
            appliedDate: now,
            lastUpdated: now,
            latestNote: 'Recruiter call scheduled',
          ),
          JobApplication(
            id: '2',
            company: 'Acme',
            role: 'Support Engineer',
            status: JobStatus.applied,
            appliedDate: now,
            lastUpdated: now,
            latestNote: 'Application received',
          ),
        ],
      );

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(controller: controller),
      ),
    );

    expect(find.text('Stripe'), findsOneWidget);
    expect(find.text('Acme'), findsOneWidget);

    await tester.tap(find.text('Interview (1)'));
    await tester.pump();

    expect(find.text('Stripe'), findsOneWidget);
    expect(find.text('Acme'), findsNothing);
  });

  testWidgets('SettingsScreen renders cleanly on narrow phone width without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final controller = TracklyController(settings: _InMemorySettingsService())
      ..isInitialized = true;
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(controller: controller),
      ),
    );

    expect(find.text('Trackly Settings'), findsOneWidget);
    expect(find.text('Google Account (Gmail + Drive Sync)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('AI Email Reader'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('AI Email Reader'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Deep Diagnostic Logs'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Deep Diagnostic Logs'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Privacy, Permissions & Terms'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Privacy, Permissions & Terms'), findsOneWidget);
  });

  testWidgets('LogsScreen displays and filters deep diagnostic logs safely',
      (WidgetTester tester) async {
    AppLogger.instance.clear();
    final masked = AppLogger.describeSecret('GOCSPX-superSecretValue12345');
    expect(masked, contains('prefix="GOCSPX-..."'));
    expect(masked, isNot(contains('superSecretValue12345')));

    AppLogger.instance.info(LogCategory.oauth, 'OAuth test event');
    AppLogger.instance.error(LogCategory.drive, 'Drive test error');

    await tester.pumpWidget(
      const MaterialApp(
        home: LogsScreen(),
      ),
    );
    await tester.pump(Duration.zero);

    expect(find.textContaining('OAuth test event'), findsOneWidget);
    expect(find.textContaining('Drive test error'), findsOneWidget);

    await tester.tap(find.text('OAuth (1)'));
    await tester.pump();

    expect(find.textContaining('OAuth test event'), findsOneWidget);
    expect(find.textContaining('Drive test error'), findsNothing);
  });

  testWidgets('SettingsScreen shows 1-click Google Sign-In or write-only JSON fallback',
      (WidgetTester tester) async {
    final controller = TracklyController(settings: _InMemorySettingsService())
      ..isInitialized = true;
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(controller: controller),
      ),
    );

    if (AppOAuthConfig.hasBundledCredentials) {
      expect(find.text('Sign in with Google'), findsOneWidget);
      expect(find.text('Load OAuth Config JSON'), findsNothing);
    } else {
      await tester.tap(find.text('Load OAuth Config JSON'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).last,
        '{"installed":{"client_id":"123.apps.googleusercontent.com","client_secret":"GOCSPX-testsecret123"}}',
      );
      await tester.tap(find.text('Import & Hide'));
      await tester.pumpAndSettle();

      expect(controller.googleClientId, '123.apps.googleusercontent.com');
      expect(controller.googleClientSecret, 'GOCSPX-testsecret123');
      expect(find.text('Sign in with Google'), findsOneWidget);
      expect(find.textContaining('123.apps.googleusercontent.com'), findsNothing);
      expect(find.textContaining('GOCSPX-testsecret123'), findsNothing);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('SettingsScreen hides all OAuth credentials and keeps user AI key write-only',
      (WidgetTester tester) async {
    final controller = TracklyController(settings: _InMemorySettingsService())
      ..isInitialized = true
      ..googleClientId = 'source.apps.googleusercontent.com'
      ..googleClientSecret = 'GOCSPX-sourceSecret123'
      ..selectedProvider = AiProviderType.gemini
      ..apiKeys[AiProviderType.gemini] = 'AIza-source-gemini-key'
      ..user = const GoogleUserProfile(
        email: 'user@gmail.com',
        name: 'Test User',
      );

    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(controller: controller),
      ),
    );

    expect(find.text('1. Google Connected'), findsOneWidget);
    expect(find.text('2. AI Reader Ready'), findsOneWidget);
    expect(find.text('Google Gemini API Key Saved ✓'), findsOneWidget);

    // No OAuth credentials, dropdowns, or previously saved AI key appear in UI.
    expect(find.textContaining('OAuth Credentials'), findsNothing);
    expect(find.textContaining('source.apps.googleusercontent.com'), findsNothing);
    expect(find.textContaining('GOCSPX-sourceSecret123'), findsNothing);
    expect(find.textContaining('AIza-source-gemini-key'), findsNothing);

    // Replace starts blank (never pre-fills the old secret).
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();
    expect(find.text('Save API Key'), findsOneWidget);
    expect(find.textContaining('AIza-source-gemini-key'), findsNothing);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(controller.activeApiKey, isEmpty);
  });

  test('AppOAuthConfig and refreshGoogleDesktopToken use HTTPS proxy without sending client_secret',
      () async {
    expect(
      () => AppOAuthConfig.resolveTokenEndpoint('http://example.com/token'),
      throwsArgumentError,
    );

    Uri? capturedUri;
    Map<String, String>? capturedFields;
    final mockClient = MockClient((request) async {
      capturedUri = request.url;
      capturedFields = request.bodyFields;
      return http.Response(
        jsonEncode({'access_token': 'new-access-token', 'expires_in': 3600}),
        200,
      );
    });

    final result = await refreshGoogleDesktopToken(
      clientId: 'app-id.apps.googleusercontent.com',
      clientSecret: 'should-never-be-sent',
      tokenProxyUrl: 'https://auth.trackly.example/token',
      refreshToken: 'refresh-123',
      httpClient: mockClient,
    );

    expect(capturedUri.toString(), 'https://auth.trackly.example/token');
    expect(capturedFields?['client_id'], 'app-id.apps.googleusercontent.com');
    expect(capturedFields?['refresh_token'], 'refresh-123');
    expect(capturedFields?.containsKey('client_secret'), isFalse);
    expect(result.accessToken, 'new-access-token');
  });
}
