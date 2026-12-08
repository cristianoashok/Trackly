import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'services/app_logger.dart';
import 'state/trackly_controller.dart';
import 'ui/screens/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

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
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2563EB),
          brightness: Brightness.light,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3B82F6),
          brightness: Brightness.dark,
        ),
      ),
      themeMode: ThemeMode.system,
      home: HomeScreen(controller: _controller),
    );
  }
}
