import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/job_application.dart';
import 'app_logger.dart';

/// Bridges Dart to native Android WorkManager periodic background scans and
/// local notification alerts (safely no-oping on non-Android platforms).
class BackgroundSyncService {
  static const MethodChannel _channel = MethodChannel('trackly/background_sync');

  static bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  static Future<void> schedulePeriodicScan({
    required bool enabled,
    required int intervalMinutes,
  }) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('schedulePeriodicScan', {
        'enabled': enabled,
        'intervalMinutes': intervalMinutes < 15 ? 15 : intervalMinutes,
      });
    } catch (e) {
      AppLogger.instance.warn(
        LogCategory.app,
        'Background schedule update skipped: $e',
      );
    }
  }

  static Future<void> requestNotificationPermission() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('requestNotificationPermission');
    } catch (_) {}
  }

  /// Filters newly added/updated jobs that deserve a push notification:
  /// Interviews, Tests, Offers, or Priority Rejections.
  static List<JobApplication> filterNotifiableUpdates({
    required List<JobApplication> previousJobs,
    required List<JobApplication> nextJobs,
  }) {
    final prevById = {for (final j in previousJobs) j.id: j};
    final notable = <JobApplication>[];

    for (final job in nextJobs) {
      final old = prevById[job.id];
      final changed = old == null ||
          old.status != job.status ||
          job.timeline.length > old.timeline.length;
      if (!changed) continue;

      final isMilestone = job.status == JobStatus.interview ||
          job.status == JobStatus.test ||
          job.status == JobStatus.offer;
      final isPriorityRejection =
          job.isPriority && job.status == JobStatus.rejected;

      if (isMilestone || isPriorityRejection) {
        notable.add(job);
      }
    }
    return notable;
  }

  static Future<void> notifyImportantUpdates(
    List<JobApplication> notableJobs,
  ) async {
    if (!_isAndroid || notableJobs.isEmpty) return;

    final title = notableJobs.length == 1
        ? '${notableJobs.first.company}: ${notableJobs.first.status.label}'
        : '${notableJobs.length} Job Updates Found';
    final body = notableJobs.length == 1
        ? '${notableJobs.first.role} • ${notableJobs.first.latestNote}'
        : notableJobs
            .take(3)
            .map((j) => '${j.company} (${j.status.label})')
            .join(' • ');

    try {
      await _channel.invokeMethod<void>('showUpdateNotification', {
        'title': title,
        'body': body,
      });
    } catch (e) {
      AppLogger.instance.warn(
        LogCategory.app,
        'Notification display skipped: $e',
      );
    }
  }
}
