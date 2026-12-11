import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'services/app_logger.dart';
import 'state/trackly_controller.dart';
import 'ui/diagnostics.dart';
import 'ui/screens/main_shell.dart';
import 'ui/theme/trackly_theme.dart';
import 'ui/widgets/nocturne_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Diagnostics first: load earlier sessions' log and start recording
  // before anything else (even before sign-in).
  await AppLogger.instance.init();
  Diagnostics.start();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF000000),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  var handlingError = false;
  final originalOnError = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    if (!handlingError) {
      handlingError = true;
      try {
        AppLogger.instance.error(
          LogCategory.ui,
          'FlutterError: ${details.exceptionAsString()}',
        );
      } finally {
        handlingError = false;
      }
    }
    originalOnError?.call(details);
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    if (!handlingError) {
      handlingError = true;
      try {
        AppLogger.instance.error(
          LogCategory.ui,
          'Uncaught error: $error\n$stack',
        );
      } finally {
        handlingError = false;
      }
    }
    return false;
  };

  runApp(const TracklyApp());
}

/// Headless entrypoint invoked periodically by Android WorkManager so new
/// job updates and notifications arrive even when Trackly is closed.
@pragma('vm:entry-point')
Future<void> backgroundScanMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = TracklyController();
  var ok = true;
  try {
    await controller.initialize();
    if (controller.user != null &&
        controller.autoScanEnabled &&
        controller.data.scanStartDate != null) {
      await controller.scanEmails();
    }
  } catch (e) {
    ok = false;
    AppLogger.instance.error(
      LogCategory.app,
      'Background WorkManager scan error: $e',
    );
  } finally {
    controller.dispose();
    try {
      await const MethodChannel('trackly/background_worker')
          .invokeMethod<void>('finish', {'ok': ok});
    } catch (_) {}
  }
}

class TracklyApp extends StatefulWidget {
  const TracklyApp({super.key});

  @override
  State<TracklyApp> createState() => _TracklyAppState();
}

class _TracklyAppState extends State<TracklyApp> {
  final TracklyController _controller = TracklyController();

  @override
  void initState() {
    super.initState();
    _controller.initialize();
    _controller.loadUiPrefs().then((_) {
      if (!mounted) return;
      // Restore saved UI preferences, then keep saving them when they change.
      TracklyPrefs.boardView.value = _controller.boardViewPref;
      TracklyMotion.calm.value = _controller.calmModePref;
      TracklyPrefs.boardView.addListener(_saveBoardView);
      TracklyMotion.calm.addListener(_saveCalmMode);
    });
  }

  void _saveBoardView() =>
      _controller.saveBoardViewPref(TracklyPrefs.boardView.value);

  void _saveCalmMode() => _controller.saveCalmModePref(TracklyMotion.calm.value);

  @override
  void dispose() {
    TracklyPrefs.boardView.removeListener(_saveBoardView);
    TracklyMotion.calm.removeListener(_saveCalmMode);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorObservers: [DiagnosticsNavigatorObserver()],
      title: 'Trackly',
      debugShowCheckedModeBanner: false,
      theme: TracklyTheme.light(),
      darkTheme: TracklyTheme.dark(),
      // Design 2 "Nocturne" is dark-only for now.
      themeMode: ThemeMode.dark,
      // In-app Calm mode reports reduced motion to the whole app.
      builder: (context, child) => ValueListenableBuilder<bool>(
        valueListenable: TracklyMotion.calm,
        builder: (context, calm, _) {
          final mq = MediaQuery.of(context);
          // Auto-fit: the layout is designed for a 420-wide screen. Narrower
          // phones get the whole UI scaled down evenly (never up), so every
          // phone shows the same proportions without anything looking oversized.
          final w = mq.size.width;
          final scale = w <= 0 ? 1.0 : (w / 420).clamp(0.78, 1.0).toDouble();
          final inner = MediaQuery(
            data: mq.copyWith(
              disableAnimations: mq.disableAnimations || calm,
              size: mq.size / scale,
              padding: mq.padding / scale,
              viewPadding: mq.viewPadding / scale,
              viewInsets: mq.viewInsets / scale,
              systemGestureInsets: mq.systemGestureInsets / scale,
              devicePixelRatio: mq.devicePixelRatio * scale,
            ),
            child: child ?? const SizedBox.shrink(),
          );
          if (scale >= 1.0) return inner;
          return FittedBox(
            fit: BoxFit.fill,
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: mq.size.width / scale,
              height: mq.size.height / scale,
              child: inner,
            ),
          );
        },
      ),
      home: MainShell(controller: _controller),
    );
  }
}
