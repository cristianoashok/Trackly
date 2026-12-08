import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trackly/models/job_application.dart';
import 'package:trackly/services/app_logger.dart';
import 'package:trackly/state/trackly_controller.dart';
import 'package:trackly/ui/screens/home_screen.dart';
import 'package:trackly/ui/screens/logs_screen.dart';
import 'package:trackly/ui/screens/settings_screen.dart';

void main() {
  testWidgets('HomeScreen renders Trackly header and empty welcome actions',
      (WidgetTester tester) async {
    final controller = TracklyController()..isInitialized = true;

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
    final controller = TracklyController()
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

    final controller = TracklyController()..isInitialized = true;
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(controller: controller),
      ),
    );

    expect(find.text('Trackly Settings'), findsOneWidget);
    expect(find.text('Google Account (Gmail + Drive Sync)'), findsOneWidget);
    expect(find.text('AI Email Reader'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Deep Diagnostic Logs'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Deep Diagnostic Logs'), findsOneWidget);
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

    expect(find.textContaining('OAuth test event'), findsOneWidget);
    expect(find.textContaining('Drive test error'), findsOneWidget);

    await tester.tap(find.text('OAuth (1)'));
    await tester.pump();

    expect(find.textContaining('OAuth test event'), findsOneWidget);
    expect(find.textContaining('Drive test error'), findsNothing);
  });
}
