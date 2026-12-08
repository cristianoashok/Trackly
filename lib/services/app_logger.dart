import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

enum LogCategory {
  app,
  oauth,
  drive,
  gmail,
  ai,
  ui;

  String get label {
    switch (this) {
      case LogCategory.app:
        return 'App';
      case LogCategory.oauth:
        return 'OAuth';
      case LogCategory.drive:
        return 'Drive';
      case LogCategory.gmail:
        return 'Gmail';
      case LogCategory.ai:
        return 'AI';
      case LogCategory.ui:
        return 'UI/Error';
    }
  }
}

class AppLogEntry {
  final DateTime timestamp;
  final LogCategory category;
  final String level;
  final String message;

  const AppLogEntry({
    required this.timestamp,
    required this.category,
    required this.level,
    required this.message,
  });

  String formatLine() {
    final h = timestamp.hour.toString().padLeft(2, '0');
    final m = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    final ms = timestamp.millisecond.toString().padLeft(3, '0');
    return '[$h:$m:$s.$ms] [$level] [${category.label}] $message';
  }
}

/// Captures deep diagnostic logs inside Trackly (OAuth, Drive, Gmail, AI,
/// and Flutter errors) so users can inspect or copy logs directly on their
/// phone without needing a USB cable.
class AppLogger extends ChangeNotifier {
  AppLogger._();

  static final AppLogger instance = AppLogger._();
  static const int _maxEntries = 500;

  final List<AppLogEntry> _entries = [];
  bool deepLoggingEnabled = true;
  bool _notifyScheduled = false;

  List<AppLogEntry> get entries => List.unmodifiable(_entries);

  void log(
    LogCategory category,
    String message, {
    String level = 'INFO',
    bool verboseOnly = false,
  }) {
    if (verboseOnly && !deepLoggingEnabled) return;

    final entry = AppLogEntry(
      timestamp: DateTime.now(),
      category: category,
      level: level,
      message: message,
    );
    _entries.add(entry);
    if (_entries.length > _maxEntries) {
      _entries.removeRange(0, _entries.length - _maxEntries);
    }
    debugPrint('[Trackly ${category.label}] [$level] $message');
    _scheduleNotify();
  }

  /// Defers ChangeNotifier updates out of synchronous build/layout/error
  /// phases so logging inside FlutterError.onError can never recurse or freeze.
  void _scheduleNotify() {
    if (_notifyScheduled || !hasListeners) return;
    _notifyScheduled = true;
    Timer.run(() {
      _notifyScheduled = false;
      if (hasListeners) {
        notifyListeners();
      }
    });
  }

  void info(LogCategory category, String message, {bool verboseOnly = false}) {
    log(category, message, level: 'INFO', verboseOnly: verboseOnly);
  }

  void warn(LogCategory category, String message) {
    log(category, message, level: 'WARN');
  }

  void error(LogCategory category, String message) {
    log(category, message, level: 'ERROR');
  }

  void clear() {
    _entries.clear();
    _scheduleNotify();
  }

  String exportAllText() {
    return _entries.map((e) => e.formatLine()).join('\n');
  }

  /// Safely summarizes a secret/key for diagnostics (prefix + length + 4-char
  /// irreversible checksum) without ever revealing the full sensitive value.
  static String describeSecret(String? value) {
    final raw = value ?? '';
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'empty';
    final prefixLen = trimmed.length >= 7 ? 7 : trimmed.length;
    final prefix = trimmed.substring(0, prefixLen);
    final hash4 = sha256.convert(utf8.encode(trimmed)).toString().substring(0, 4);
    final hasWhitespace = raw != trimmed;
    return 'prefix="$prefix..." len=${trimmed.length} sha4=$hash4${hasWhitespace ? " (had_whitespace)" : ""}';
  }

  /// Safely summarizes a Google Client ID (prefix + suffix + length).
  static String describeClientId(String? value) {
    final raw = value ?? '';
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'empty';
    final start = trimmed.length >= 12 ? trimmed.substring(0, 12) : trimmed;
    final end = trimmed.length >= 28
        ? trimmed.substring(trimmed.length - 28)
        : trimmed;
    return '"$start...$end" len=${trimmed.length}';
  }
}
