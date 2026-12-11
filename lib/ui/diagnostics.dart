import 'dart:async';
import 'dart:ui' show FrameTiming;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../config/build_info.dart';
import '../services/app_logger.dart';
import 'widgets/nocturne_widgets.dart';

/// Temporary deep diagnostics, always on until the open bugs are fixed.
/// Records every touch (position + the text under the finger, never typed
/// text), tab / screen / dialog changes, dock show/hide with who caused it,
/// app lifecycle, screen-size changes and slow frames. Everything goes to the
/// Logs screen (category "Diag") and is saved across restarts.
class Diagnostics {
  Diagnostics._();

  static bool _started = false;
  static final Map<int, ({Offset pos, DateTime at, String label})> _down = {};

  static int _slowFrames = 0;
  static int _worstBuildMs = 0;
  static int _worstRasterMs = 0;
  static int _totalFrames = 0;

  static void start() {
    if (_started) return;
    _started = true;
    final log = AppLogger.instance;
    final mode = kReleaseMode
        ? 'release'
        : kProfileMode
            ? 'profile'
            : 'debug';
    log.diag('===== App started · build $kBuildLabel · mode $mode · '
        '${defaultTargetPlatform.name} =====');

    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);

    TracklyPrefs.tab.addListener(() {
      const names = ['Jobs', 'Insights', 'Settings'];
      final t = TracklyPrefs.tab.value;
      log.diag('Tab -> ${t >= 0 && t < names.length ? names[t] : t}');
    });
    TracklyPrefs.dockHidden.addListener(() {
      log.diag('Dock ${TracklyPrefs.dockHidden.value ? 'HIDDEN' : 'SHOWN'} '
          '(set by ${_caller()})');
    });
    TracklyPrefs.boardView.addListener(() {
      log.diag('Board view = ${TracklyPrefs.boardView.value}');
    });
    TracklyMotion.calm.addListener(() {
      log.diag('Calm mode = ${TracklyMotion.calm.value}');
    });

    WidgetsBinding.instance.addObserver(_Observer());

    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    Timer.periodic(const Duration(seconds: 2), (_) => _reportFrames());
  }

  // ------------------------------------------------------------- touches

  static void _onPointer(PointerEvent e) {
    if (e is PointerDownEvent) {
      _down[e.pointer] =
          (pos: e.position, at: DateTime.now(), label: _labelAt(e));
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      final d = _down.remove(e.pointer);
      if (d == null) return;
      final delta = e.position - d.pos;
      final ms = DateTime.now().difference(d.at).inMilliseconds;
      final kind = e is PointerCancelEvent
          ? 'cancel'
          : delta.distance < 18
              ? (ms > 450 ? 'long-press' : 'tap')
              : 'swipe(${delta.dx.round()},${delta.dy.round()})';
      AppLogger.instance.diag(
          'Touch $kind at (${d.pos.dx.round()},${d.pos.dy.round()}) '
          '${ms}ms on ${d.label}');
    }
  }

  /// The visible text under the finger, e.g. "Open" or "QuikrSignal".
  /// Text fields are skipped, so nothing the user typed is ever logged.
  static String _labelAt(PointerEvent e) {
    try {
      final result = HitTestResult();
      WidgetsBinding.instance.hitTestInView(result, e.position, e.viewId);
      for (final entry in result.path) {
        final t = entry.target;
        if (t is RenderEditable) return '[text field]';
        if (t is RenderParagraph) {
          final text = t.text.toPlainText().replaceAll('\n', ' ').trim();
          final isIcon = text.isNotEmpty &&
              text.runes.every((r) => r >= 0xE000 && r <= 0xF8FF);
          if (text.isEmpty || isIcon) continue;
          return '"${text.length > 40 ? '${text.substring(0, 40)}…' : text}"';
        }
      }
    } catch (_) {}
    return '(no text)';
  }

  // -------------------------------------------------------------- frames

  static void _onTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      _totalFrames++;
      final b = t.buildDuration.inMilliseconds;
      final r = t.rasterDuration.inMilliseconds;
      if (b > 16 || r > 16) {
        _slowFrames++;
        if (b > _worstBuildMs) _worstBuildMs = b;
        if (r > _worstRasterMs) _worstRasterMs = r;
      }
    }
  }

  static void _reportFrames() {
    if (_slowFrames > 0) {
      AppLogger.instance.diag('Slow frames: $_slowFrames of $_totalFrames in '
          'last 2s (worst build ${_worstBuildMs}ms, raster ${_worstRasterMs}ms)');
    }
    _slowFrames = 0;
    _totalFrames = 0;
    _worstBuildMs = 0;
    _worstRasterMs = 0;
  }

  // --------------------------------------------------------------- utils

  /// Who changed a value: the first Trackly frames of the current stack.
  static String _caller() {
    final lines = StackTrace.current
        .toString()
        .split('\n')
        .where((l) =>
            l.contains('package:trackly/') && !l.contains('diagnostics.dart'))
        .take(3)
        .map((l) => l.replaceAll(RegExp(r'^#\d+\s+'), '').trim())
        .toList();
    return lines.isEmpty ? 'framework' : lines.join(' <- ');
  }
}

/// Logs every route push/pop (pages, dialogs, bottom sheets).
class DiagnosticsNavigatorObserver extends NavigatorObserver {
  String _name(Route<dynamic>? r) {
    if (r == null) return 'none';
    final n = r.settings.name;
    return n == null || n.isEmpty ? r.runtimeType.toString() : n;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      AppLogger.instance
          .diag('Route push ${_name(route)} (over ${_name(previousRoute)})');

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      AppLogger.instance
          .diag('Route pop ${_name(route)} (back to ${_name(previousRoute)})');

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      AppLogger.instance.diag('Route removed ${_name(route)}');

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      AppLogger.instance
          .diag('Route replace ${_name(oldRoute)} -> ${_name(newRoute)}');
}

class _Observer with WidgetsBindingObserver {
  Size? _lastSize;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    AppLogger.instance.diag('App lifecycle -> ${state.name}');
  }

  @override
  void didChangeMetrics() {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return;
    final v = views.first;
    final size = v.physicalSize / v.devicePixelRatio;
    if (size == _lastSize) return;
    _lastSize = size;
    AppLogger.instance.diag(
        'Screen size ${size.width.round()}x${size.height.round()} '
        '(dpr ${v.devicePixelRatio.toStringAsFixed(2)})');
  }
}
