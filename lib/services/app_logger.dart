import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'storage/log_file_stub.dart'
    if (dart.library.io) 'storage/log_file_io.dart';

enum LogCategory {
  app,
  oauth,
  drive,
  gmail,
  ai,
  ui,
  diag;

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
      case LogCategory.diag:
        return 'Diag';
    }
  }

  static LogCategory? fromLabel(String label) {
    for (final c in LogCategory.values) {
      if (c.label == label) return c;
    }
    return null;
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

  /// One line for the log file: date + [formatLine], newlines flattened.
  String fileLine() {
    final y = timestamp.year.toString().padLeft(4, '0');
    final mo = timestamp.month.toString().padLeft(2, '0');
    final d = timestamp.day.toString().padLeft(2, '0');
    return '$y-$mo-$d ${formatLine().replaceAll('\n', ' ⏎ ')}';
  }

  static final _fileLinePattern = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2}) \[(\d{2}):(\d{2}):(\d{2})\.(\d{3})\] \[(\w+)\] \[([^\]]+)\] (.*)$');

  static AppLogEntry? parseFileLine(String line) {
    final m = _fileLinePattern.firstMatch(line);
    if (m == null) return null;
    int g(int i) => int.parse(m.group(i)!);
    return AppLogEntry(
      timestamp: DateTime(g(1), g(2), g(3), g(4), g(5), g(6), g(7)),
      category: LogCategory.fromLabel(m.group(9)!) ?? LogCategory.app,
      level: m.group(8)!,
      message: m.group(10)!,
    );
  }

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
  static const int _maxEntries = 4000;

  final List<AppLogEntry> _entries = [];
  bool deepLoggingEnabled = true;
  bool _notifyScheduled = false;

  // Saving to the diagnostics file (main app only, not background scans).
  bool _persist = false;
  final List<String> _pending = [];
  Timer? _flushTimer;

  /// Loads earlier sessions from the diagnostics file and starts saving new
  /// entries to it. Called once at app start, before anything else logs.
  Future<void> init() async {
    final previous = await readLogLines();
    final restored = <AppLogEntry>[];
    for (final line in previous) {
      final e = AppLogEntry.parseFileLine(line);
      if (e != null) restored.add(e);
    }
    final start = restored.length > _maxEntries ~/ 2
        ? restored.length - _maxEntries ~/ 2
        : 0;
    _entries.insertAll(0, restored.sublist(start));
    _persist = true;
    _scheduleFlush(); // writes anything logged before init()
  }

  void _scheduleFlush() {
    if (!_persist || _flushTimer != null) return;
    _flushTimer = Timer(const Duration(milliseconds: 800), () {
      _flushTimer = null;
      final lines = List<String>.from(_pending);
      _pending.clear();
      appendLogLines(lines);
    });
  }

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
    if (_persist) {
      _pending.add(entry.fileLine());
      _scheduleFlush();
    } else if (_pending.length < 2000) {
      // Before init(): keep it so it is saved once saving starts.
      _pending.add(entry.fileLine());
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

  /// Always-on diagnostics (taps, screens, dock, frames). Not affected by the
  /// deep-logging switch while we are chasing bugs.
  void diag(String message) {
    log(LogCategory.diag, message, level: 'DIAG');
  }

  void clear() {
    _entries.clear();
    _pending.clear();
    clearLogFile();
    _scheduleNotify();
  }

  /// Every entry with its date, oldest first (includes earlier sessions).
  String exportAllText() {
    return _entries.map((e) => e.fileLine()).join('\n');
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
