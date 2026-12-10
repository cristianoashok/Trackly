import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trackly/config/app_oauth_config.dart';
import 'package:trackly/models/ai_provider.dart';
import 'package:trackly/models/app_data.dart';
import 'package:trackly/models/email_fingerprint.dart';
import 'package:trackly/models/job_application.dart';
import 'package:trackly/services/app_logger.dart';
import 'package:trackly/services/auth/oauth_desktop.dart';
import 'package:trackly/services/auth_service.dart';
import 'package:trackly/services/company_info_service.dart';
import 'package:trackly/services/drive_sync_service.dart';
import 'package:trackly/services/job_scanner_service.dart';
import 'package:trackly/services/settings_service.dart';
import 'package:trackly/state/trackly_controller.dart';
import 'package:trackly/ui/screens/home_screen.dart';
import 'package:trackly/ui/screens/insights_screen.dart';
import 'package:trackly/ui/screens/logs_screen.dart';
import 'package:trackly/ui/screens/settings_screen.dart';
import 'package:trackly/ui/screens/trash_bin_screen.dart';
import 'package:trackly/ui/theme/trackly_theme.dart';
import 'package:trackly/ui/widgets/glass_surface.dart';
import 'package:trackly/ui/widgets/job_detail_sheet.dart';

class _InMemorySettingsService extends SettingsService {
  TracklyCloudData _cloudData = TracklyCloudData.empty();
  String _clientId = '';
  String _clientSecret = '';
  AiProviderType _provider = AiProviderType.gemini;
  final Map<AiProviderType, String> _keys = {};
  String _copilotEndpoint = '';
  bool _autoScanEnabled = false;
  int _autoScanMinutes = 30;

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

  Set<AiProviderType> _aiNotice = {};
  bool _boardView = false;
  bool _calmMode = false;

  @override
  Future<Set<AiProviderType>> loadAiNoticeAccepted() async => {..._aiNotice};

  @override
  Future<void> saveAiNoticeAccepted(Set<AiProviderType> providers) async =>
      _aiNotice = {...providers};

  @override
  Future<bool> loadBoardView() async => _boardView;

  @override
  Future<void> saveBoardView(bool enabled) async => _boardView = enabled;

  @override
  Future<bool> loadCalmMode() async => _calmMode;

  @override
  Future<void> saveCalmMode(bool enabled) async => _calmMode = enabled;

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

  @override
  Future<bool> loadAutoScanEnabled() async => _autoScanEnabled;

  @override
  Future<void> saveAutoScanEnabled(bool enabled) async =>
      _autoScanEnabled = enabled;

  @override
  Future<int> loadAutoScanMinutes() async => _autoScanMinutes;

  @override
  Future<void> saveAutoScanMinutes(int minutes) async =>
      _autoScanMinutes = minutes;
}

void main() {
  testWidgets('HomeScreen renders Trackly header without manual Add Job or Drive sync icon',
      (WidgetTester tester) async {
    final controller = TracklyController(settings: _InMemorySettingsService())
      ..isInitialized = true
      ..user = const GoogleUserProfile(
        email: 'user@gmail.com',
        name: 'Test User',
      );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(controller: controller),
      ),
    );

    expect(find.text('Trackly'), findsOneWidget);
    expect(find.text('Welcome to Trackly'), findsOneWidget);
    expect(find.text('Scan Emails'), findsOneWidget);
    expect(find.text('Add Job'), findsNothing);
    expect(find.text('Preview Sample Data'), findsNothing);
    expect(find.byIcon(Icons.cloud_done_outlined), findsNothing);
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

    await tester.ensureVisible(find.text('Interview (1)'));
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
    await Scrollable.ensureVisible(
      tester.element(find.text('Replace')),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();
    expect(find.text('Save API Key'), findsOneWidget);
    expect(find.textContaining('AIza-source-gemini-key'), findsNothing);

    await Scrollable.ensureVisible(
      tester.element(find.text('Cancel')),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(
      tester.element(find.text('Remove')),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(controller.activeApiKey, isEmpty);
  });

  test('refreshGoogleDesktopToken posts straight to Google\'s token endpoint',
      () async {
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
      clientSecret: 'desktop-client-secret',
      refreshToken: 'refresh-123',
      httpClient: mockClient,
    );

    expect(capturedUri, AppOAuthConfig.tokenEndpoint);
    expect(capturedUri.toString(), 'https://oauth2.googleapis.com/token');
    expect(capturedFields?['client_id'], 'app-id.apps.googleusercontent.com');
    expect(capturedFields?['client_secret'], 'desktop-client-secret');
    expect(capturedFields?['refresh_token'], 'refresh-123');
    expect(result.accessToken, 'new-access-token');
  });

  testWidgets('HomeScreen sorts jobs cleanly on narrow phone width',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final now = DateTime(2026, 12, 8);
    final controller = TracklyController(settings: _InMemorySettingsService())
      ..isInitialized = true
      ..data = TracklyCloudData(
        updatedAt: now,
        jobs: [
          JobApplication(
            id: '1',
            company: 'Zebra Corp',
            role: 'PM',
            status: JobStatus.rejected,
            appliedDate: DateTime(2026, 12, 1),
            lastUpdated: now,
            latestNote: 'Declined',
          ),
          JobApplication(
            id: '2',
            company: 'Acme Labs',
            role: 'Analyst',
            status: JobStatus.interview,
            appliedDate: DateTime(2026, 12, 5),
            lastUpdated: DateTime(2026, 12, 6),
            latestNote: 'Interview invite',
          ),
        ],
      );

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(controller: controller),
      ),
    );

    // Default: Latest Update -> Zebra Corp first.
    final zebraYDefault = tester.getTopLeft(find.text('Zebra Corp')).dy;
    final acmeYDefault = tester.getTopLeft(find.text('Acme Labs')).dy;
    expect(zebraYDefault, lessThan(acmeYDefault));

    // Switch sort to Company A-Z -> Acme Labs first.
    await tester.tap(find.byIcon(Icons.sort_rounded));
    await tester.pumpAndSettle();
    await tester.tap(
      find.ancestor(
        of: find.text('Company A–Z'),
        matching: find.byType(InkWell),
      ).first,
    );
    await tester.pumpAndSettle();

    final acmeYSorted = tester.getTopLeft(find.text('Acme Labs')).dy;
    final zebraYSorted = tester.getTopLeft(find.text('Zebra Corp')).dy;
    expect(acmeYSorted, lessThan(zebraYSorted));
    expect(tester.takeException(), isNull);
  });

  testWidgets('JobDetailSheet edits company/role and merges duplicate cleanly with Drive tombstone',
      (WidgetTester tester) async {
    final controller = TracklyController(settings: _InMemorySettingsService())
      ..isInitialized = true
      ..data = TracklyCloudData(
        updatedAt: DateTime(2026, 12, 8),
        fingerprints: {
          'email_dup': EmailFingerprint(
            messageId: 'email_dup',
            contentHash: 'h_dup',
            scannedAt: DateTime(2026, 12, 7),
            outcome: FingerprintOutcome.processed,
            matchedJobId: 'job_dup',
          ),
        },
        jobs: [
          JobApplication(
            id: 'job_main',
            company: 'BlackRock Inc',
            role: 'General Role',
            status: JobStatus.applied,
            appliedDate: DateTime(2026, 11, 5),
            lastUpdated: DateTime(2026, 11, 5),
            latestNote: 'Application received',
            timeline: [
              JobTimelineEvent(
                status: JobStatus.applied,
                date: DateTime(2026, 11, 5),
                note: 'Application received',
                emailId: 'email_main',
              ),
            ],
          ),
          JobApplication(
            id: 'job_dup',
            company: 'BlackRock',
            role: 'Associate, Product Manager',
            status: JobStatus.rejected,
            appliedDate: DateTime(2026, 11, 20),
            lastUpdated: DateTime(2026, 11, 20),
            latestNote: 'Moving forward with other candidates',
            timeline: [
              JobTimelineEvent(
                status: JobStatus.rejected,
                date: DateTime(2026, 11, 20),
                note: 'Moving forward with other candidates',
                emailId: 'email_dup',
              ),
            ],
          ),
        ],
      );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JobDetailSheet(
            job: controller.data.jobs.first,
            controller: controller,
          ),
        ),
      ),
    );

    // 1. Edit Company & Role.
    await tester.tap(find.byTooltip('Edit Company & Role'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'BlackRock Inc'),
      'BlackRock',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(controller.data.jobs.first.company, 'BlackRock');

    // 2. Merge duplicate job into job_main.
    await tester.scrollUntilVisible(
      find.text('Merge'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Merge'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Associate, Product Manager'));
    await tester.pumpAndSettle();

    expect(controller.data.jobs.length, 1);
    final merged = controller.data.jobs.single;
    expect(merged.company, 'BlackRock');
    expect(merged.role, 'Associate, Product Manager');
    expect(merged.status, JobStatus.rejected);
    expect(merged.timeline.length, 2);
    expect(controller.data.fingerprints['email_dup']?.matchedJobId, 'job_main');
    expect(controller.data.deletedJobIds, contains('job_dup'));

    // Merging with an older remote Drive copy must keep job_dup deleted.
    final staleRemote = TracklyCloudData(
      updatedAt: DateTime(2026, 11, 25),
      jobs: [merged.copyWith(id: 'job_dup')],
    );
    final synced = controller.data.mergeWith(staleRemote);
    expect(synced.jobs.map((j) => j.id), ['job_main']);
  });

  testWidgets('HomeScreen Stop button, tap to Timeline with email evidence line, long-press popup, and Auto-Scan settings',
      (WidgetTester tester) async {
    final now = DateTime(2026, 12, 8);
    final controller = TracklyController(settings: _InMemorySettingsService())
      ..isInitialized = true
      ..data = TracklyCloudData(
        scanStartDate: DateTime(2026, 11, 1),
        updatedAt: now,
        jobs: [
          JobApplication(
            id: 'br_1',
            company: 'BlackRock',
            role: 'Associate, Product Manager',
            status: JobStatus.rejected,
            appliedDate: DateTime(2026, 11, 5),
            lastUpdated: now,
            latestNote: 'Moving forward with other candidates',
            timeline: [
              JobTimelineEvent(
                status: JobStatus.rejected,
                date: now,
                note: 'Application not moving forward',
                evidenceQuote:
                    'We have decided to move forward with other candidates at this time.',
                emailSubject: 'Your application to BlackRock',
              ),
            ],
          ),
        ],
      );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(controller: controller),
      ),
    );

    // Front card omits brief note, top summary box, and swipe-down RefreshIndicator.
    expect(find.text('Moving forward with other candidates'), findsNothing);
    expect(find.byType(RefreshIndicator), findsNothing);
    expect(find.textContaining('In Progress'), findsNothing);

    // 1. Scan turns into Stop when scanning.
    controller.isScanning = true;
    controller.scanProgress = const ScanProgress(message: 'Scanning...');
    controller.notifyListeners();
    await tester.pump();

    expect(find.text('Stop'), findsOneWidget);
    await tester.tap(find.text('Stop'));
    await tester.pump();
    expect(controller.isStoppingScan, isTrue);

    controller.isScanning = false;
    controller.scanProgress = null;
    controller.notifyListeners();
    await tester.pump();

    // 2. Tapping a job card opens Timeline, Status & Notes directly and shows email line.
    await tester.tap(find.text('BlackRock'));
    await tester.pumpAndSettle();
    expect(find.text('Timeline'), findsOneWidget);
    expect(
      find.textContaining(
        'Email line: "We have decided to move forward with other candidates at this time."',
      ),
      findsOneWidget,
    );
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // 3. Long-pressing a job card opens Quick Action popup with Priority + Move to Delete Bin.
    await tester.longPress(find.text('BlackRock'));
    await tester.pumpAndSettle();
    expect(find.text('Mark as Priority'), findsOneWidget);
    expect(find.text('Move to Delete Bin'), findsOneWidget);
    expect(find.text('Edit Company & Role'), findsOneWidget);

    await tester.tap(find.text('Mark as Priority'));
    await tester.pumpAndSettle();
    expect(controller.data.jobs.single.isPriority, isTrue);

    // 4. Even when Rejected, a Priority job appears in the Priority filter tab.
    await tester.tap(find.text('Priority (1)'));
    await tester.pumpAndSettle();
    expect(find.text('BlackRock'), findsOneWidget);
    expect(find.text('Rejected'), findsOneWidget);

    // 5. SettingsScreen Auto-Scan Schedule toggle + interval chips.
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(controller: controller),
      ),
    );
    await tester.scrollUntilVisible(
      find.text('Auto-scan inbox & sync Drive'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(
      tester.element(find.text('Auto-scan inbox & sync Drive')),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Auto-scan inbox & sync Drive'));
    await tester.pumpAndSettle();
    expect(controller.autoScanEnabled, isTrue);

    await tester.scrollUntilVisible(
      find.text('15 min'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(
      tester.element(find.text('15 min')),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('15 min'));
    await tester.pumpAndSettle();
    expect(controller.autoScanIntervalMinutes, 15);
  });

  testWidgets('Delete Bin supports 30-day auto-expiry, Recover, Delete Forever, and Delete All',
      (WidgetTester tester) async {
    final now = DateTime(2026, 12, 8);
    final controller = TracklyController(settings: _InMemorySettingsService())
      ..isInitialized = true
      ..data = TracklyCloudData(
        updatedAt: now,
        jobs: [
          JobApplication(
            id: 'j1',
            company: 'Stripe',
            role: 'Analyst',
            status: JobStatus.applied,
            appliedDate: now,
            lastUpdated: now,
            latestNote: 'Applied',
          ),
          JobApplication(
            id: 'j2',
            company: 'Notion',
            role: 'PM',
            status: JobStatus.applied,
            appliedDate: now,
            lastUpdated: now,
            latestNote: 'Applied',
          ),
        ],
        trashedJobs: [
          JobApplication(
            id: 'expired_job',
            company: 'OldCo',
            role: 'Intern',
            status: JobStatus.rejected,
            appliedDate: now.subtract(const Duration(days: 40)),
            lastUpdated: now.subtract(const Duration(days: 35)),
            deletedAt: now.subtract(const Duration(days: 31)),
            latestNote: 'Expired',
          ),
        ],
      );
    addTearDown(controller.dispose);

    // Move Stripe & Notion into Delete Bin, then purge >30d expired OldCo.
    await controller.deleteJob('j1');
    await controller.deleteJob('j2');
    expect(controller.data.jobs, isEmpty);
    expect(controller.data.trashedJobs.map((j) => j.id), containsAll(['j1', 'j2']));
    expect(controller.data.deletedJobIds, contains('expired_job'));

    await tester.pumpWidget(
      MaterialApp(
        home: TrashBinScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Delete Bin (2)'), findsOneWidget);
    expect(find.text('Stripe'), findsOneWidget);
    expect(find.text('Notion'), findsOneWidget);

    // Recover Notion (top item since deleted last).
    await tester.tap(find.text('Recover').first);
    await tester.pumpAndSettle();
    expect(controller.data.jobs.map((j) => j.company), ['Notion']);
    expect(controller.data.trashedJobs.map((j) => j.company), ['Stripe']);

    // Delete All clears remaining bin items and tombstones them.
    await tester.tap(find.text('Delete All'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete All'));
    await tester.pumpAndSettle();

    expect(controller.data.trashedJobs, isEmpty);
    expect(controller.data.deletedJobIds, contains('j1'));
  });

  testWidgets('JobDetailSheet shows simple company info, share price, profit, and Status dropdown',
      (WidgetTester tester) async {
    CompanyInfoService.clearCache();
    final mockInfoHttp = MockClient((request) async {
      final url = request.url.toString();
      if (url.contains('en.wikipedia.org/w/api.php')) {
        return http.Response(
          jsonEncode({
            'query': {
              'search': [
                {'title': 'BlackRock'}
              ],
            },
          }),
          200,
        );
      }
      if (url.contains('en.wikipedia.org/api/rest_v1/page/summary/')) {
        return http.Response(
          jsonEncode({
            'description': 'American multinational investment company',
            'wikibase_item': 'Q219635',
            'extract':
                'BlackRock is a large investment company that manages money for people and institutions.',
          }),
          200,
        );
      }
      if (url.contains('www.wikidata.org/w/api.php') &&
          url.contains('ids=Q219635')) {
        return http.Response(
          jsonEncode({
            'entities': {
              'Q219635': {
                'descriptions': {'en': {'value': 'investment company'}},
                'claims': {
                  'P571': [
                    {
                      'mainsnak': {
                        'datavalue': {
                          'value': {'time': '+1988-01-01T00:00:00Z'}
                        }
                      }
                    }
                  ],
                  'P1128': [
                    {
                      'mainsnak': {
                        'datavalue': {
                          'value': {'amount': '+21000'}
                        }
                      }
                    }
                  ],
                  'P2139': [
                    {
                      'mainsnak': {
                        'datavalue': {
                          'value': {'amount': '+20400000000'}
                        }
                      },
                      'qualifiers': {
                        'P585': [
                          {
                            'datavalue': {
                              'value': {'time': '+2024-01-01T00:00:00Z'}
                            }
                          }
                        ]
                      }
                    }
                  ],
                  'P2295': [
                    {
                      'mainsnak': {
                        'datavalue': {
                          'value': {'amount': '+6400000000'}
                        }
                      },
                      'qualifiers': {
                        'P585': [
                          {
                            'datavalue': {
                              'value': {'time': '+2024-01-01T00:00:00Z'}
                            }
                          }
                        ]
                      }
                    }
                  ],
                  'P414': [
                    {
                      'qualifiers': {
                        'P249': [
                          {
                            'datavalue': {'value': 'BLK'}
                          }
                        ]
                      }
                    }
                  ],
                },
              },
            },
          }),
          200,
        );
      }
      if (url.contains('query1.finance.yahoo.com')) {
        return http.Response(
          jsonEncode({
            'chart': {
              'result': [
                {
                  'meta': {'regularMarketPrice': 950.0, 'currency': 'USD'}
                }
              ]
            }
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    });

    final now = DateTime(2026, 12, 8);
    final controller = TracklyController(settings: _InMemorySettingsService())
      ..isInitialized = true
      ..data = TracklyCloudData(
        updatedAt: now,
        jobs: [
          JobApplication(
            id: 'br_1',
            company: 'BlackRock',
            role: 'Associate, Product Manager',
            status: JobStatus.applied,
            appliedDate: now,
            lastUpdated: now,
            latestNote: 'Applied',
          ),
        ],
      );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JobDetailSheet(
            job: controller.data.jobs.first,
            controller: controller,
            companyInfoService: CompanyInfoService(client: mockInfoHttp),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('About BlackRock'), findsOneWidget);
    expect(find.textContaining('investment company that manages money'), findsOneWidget);
    expect(find.textContaining('BLK • \$950.00 USD', findRichText: true), findsOneWidget);
    expect(find.textContaining('\$6.4B (2024)', findRichText: true), findsOneWidget);

    // Update status via Dropdown.
    await tester.tap(find.byType(DropdownButtonFormField<JobStatus>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Interview').last);
    await tester.pumpAndSettle();
    expect(controller.data.jobs.single.status, JobStatus.interview);
  });

  test('DriveSyncService.deleteDriveDataFile deletes trackly_data.json from Drive', () async {
    var deletedCalled = false;
    final mockClient = MockClient((request) async {
      if (request.method == 'DELETE' &&
          request.url.path == '/drive/v3/files/file_123') {
        deletedCalled = true;
        return http.Response('', 204);
      }
      return http.Response('', 404);
    });

    final drive = DriveSyncService(client: mockClient);
    final deleted = await drive.deleteDriveDataFile(
      accessToken: 'tok',
      cachedFileId: 'file_123',
    );
    expect(deleted, isTrue);
    expect(deletedCalled, isTrue);
  });

  testWidgets('InsightsScreen renders response stats, funnel, and upcoming deadlines & links',
      (WidgetTester tester) async {
    final now = DateTime(2026, 12, 9);
    final controller = TracklyController(settings: _InMemorySettingsService())
      ..isInitialized = true
      ..data = TracklyCloudData(
        updatedAt: now,
        jobs: [
          JobApplication(
            id: 'j1',
            company: 'Stripe',
            role: 'Ops Analyst',
            status: JobStatus.interview,
            appliedDate: now.subtract(const Duration(days: 3)),
            lastUpdated: now,
            latestNote: 'Zoom call scheduled',
            isPriority: true,
            nextDeadline: now.add(const Duration(days: 2)),
            nextDeadlineLabel: 'Recruiter interview',
            meetingUrl: 'https://zoom.us/j/123456',
          ),
          JobApplication(
            id: 'j2',
            company: 'Acme',
            role: 'Support',
            status: JobStatus.applied,
            appliedDate: now,
            lastUpdated: now,
            latestNote: 'Applied',
          ),
        ],
      );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: InsightsScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Stats & Deadlines'), findsOneWidget);
    expect(find.text('50%'), findsNWidgets(2)); // 50% response rate & 50% interview+ rate
    expect(find.text('Upcoming Deadlines & Calls (1)'), findsOneWidget);
    expect(find.textContaining('Stripe • Recruiter interview'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('JobDetailSheet displays Deadlines, Recruiter & Links action card',
      (WidgetTester tester) async {
    final now = DateTime(2026, 12, 9);
    final controller = TracklyController(settings: _InMemorySettingsService())
      ..isInitialized = true
      ..data = TracklyCloudData(
        updatedAt: now,
        jobs: [
          JobApplication(
            id: 'j1',
            company: 'Stripe',
            role: 'Ops Analyst',
            status: JobStatus.interview,
            appliedDate: now,
            lastUpdated: now,
            latestNote: 'Recruiter call',
            nextDeadline: now.add(const Duration(days: 1)),
            nextDeadlineLabel: 'Recruiter screen',
            meetingUrl: 'https://meet.google.com/abc-defg-hij',
            recruiterName: 'Alex Rivera',
            recruiterEmail: 'alex@stripe.com',
            portalUrl: 'https://boards.greenhouse.io/stripe/jobs/1',
          ),
        ],
      );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JobDetailSheet(
            job: controller.data.jobs.first,
            controller: controller,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Deadlines, Recruiter & Links'), findsOneWidget);
    expect(find.textContaining('Alex Rivera • alex@stripe.com'), findsOneWidget);
    expect(find.text('Open Test / Call'), findsOneWidget);
    expect(find.text('Email Recruiter'), findsOneWidget);
    expect(find.text('Open Portal'), findsOneWidget);
  });

  testWidgets('SettingsScreen supports ChatGPT, Claude, and Copilot with active badges and endpoint editing',
      (WidgetTester tester) async {
    final controller = TracklyController(settings: _InMemorySettingsService())
      ..isInitialized = true
      ..copilotEndpoint = 'https://models.github.ai/inference/chat/completions';
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(controller: controller),
      ),
    );

    await tester.scrollUntilVisible(
      find.text('AI Email Reader'),
      200,
      scrollable: find.byType(Scrollable).first,
    );

    // Switch provider to Copilot (GitHub / Azure).
    await tester.tap(find.byType(DropdownButtonFormField<AiProviderType>));
    await tester.pumpAndSettle();
    expect(find.text('Listed • Coming Next'), findsNothing);
    expect(find.text('Active • OpenAI'), findsOneWidget);
    expect(find.text('Active • Anthropic'), findsOneWidget);
    expect(find.text('Active • GitHub / Azure'), findsOneWidget);

    await tester.tap(find.text('Copilot (GitHub / Azure)').last);
    await tester.pumpAndSettle();

    expect(controller.selectedProvider, AiProviderType.copilot);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            w.decoration?.labelText == 'Copilot / GitHub Models Endpoint',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Frosted glass theme renders HomeScreen & SettingsScreen cleanly in dark and light mode with reduced motion',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final now = DateTime(2026, 12, 9);
    final controller = TracklyController(settings: _InMemorySettingsService())
      ..isInitialized = true
      ..data = TracklyCloudData(
        updatedAt: now,
        jobs: [
          JobApplication(
            id: 'g1',
            company: 'Stripe',
            role: 'Product Manager',
            status: JobStatus.interview,
            appliedDate: now,
            lastUpdated: now,
            latestNote: 'Invited to final round',
            isPriority: true,
          ),
        ],
      );
    addTearDown(controller.dispose);

    for (final mode in [ThemeMode.dark, ThemeMode.light]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: TracklyTheme.light(),
          darkTheme: TracklyTheme.dark(),
          themeMode: mode,
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: HomeScreen(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TracklyBackdrop), findsOneWidget);
      expect(find.byType(FrostedAppBar), findsOneWidget);
      expect(find.byType(GlassSurface), findsWidgets);
      expect(find.text('Stripe'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
