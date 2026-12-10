import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'services/app_logger.dart';
import 'state/trackly_controller.dart';
import 'ui/screens/home_screen.dart';
import 'ui/theme/trackly_theme.dart';
import 'ui/widgets/nocturne_widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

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
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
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
          return MediaQuery(
            data: mq.copyWith(
              disableAnimations: mq.disableAnimations || calm,
            ),
            child: child ?? const SizedBox.shrink(),
          );
        },
      ),
      home: HomeScreen(controller: _controller),
    );
  }
}
