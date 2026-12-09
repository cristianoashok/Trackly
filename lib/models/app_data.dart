import 'email_fingerprint.dart';
import 'job_application.dart';

/// Full synced state stored locally and in Google Drive (`trackly_data.json`).
class TracklyCloudData {
  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final DateTime? scanStartDate;
  final DateTime? lastScanDate;
  final DateTime updatedAt;
  final List<JobApplication> jobs;
  final Map<String, EmailFingerprint> fingerprints;
  final Set<String> deletedJobIds;

  const TracklyCloudData({
    this.schemaVersion = currentSchemaVersion,
    this.scanStartDate,
    this.lastScanDate,
    required this.updatedAt,
    this.jobs = const [],
    this.fingerprints = const {},
    this.deletedJobIds = const {},
  });

  factory TracklyCloudData.empty() => TracklyCloudData(
        updatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );

  TracklyCloudData copyWith({
    DateTime? scanStartDate,
    bool clearScanStartDate = false,
    DateTime? lastScanDate,
    bool clearLastScanDate = false,
    DateTime? updatedAt,
    List<JobApplication>? jobs,
    Map<String, EmailFingerprint>? fingerprints,
    Set<String>? deletedJobIds,
  }) {
    return TracklyCloudData(
      schemaVersion: schemaVersion,
      scanStartDate:
          clearScanStartDate ? null : (scanStartDate ?? this.scanStartDate),
      lastScanDate:
          clearLastScanDate ? null : (lastScanDate ?? this.lastScanDate),
      updatedAt: updatedAt ?? this.updatedAt,
      jobs: jobs ?? this.jobs,
      fingerprints: fingerprints ?? this.fingerprints,
      deletedJobIds: deletedJobIds ?? this.deletedJobIds,
    );
  }

  /// Calculates the date from which Gmail should be queried on the next scan.
  ///
  /// - First time (`lastScanDate == null`): uses [scanStartDate].
  /// - Subsequent scans: uses `lastScanDate - 1 day` (rolling 2-day window
  ///   when scanning daily, or covering all missed days + 1 safety day).
  DateTime? computeEffectiveQueryStartDate() {
    if (lastScanDate == null) {
      return scanStartDate;
    }
    final normalizedLast = DateTime(
      lastScanDate!.year,
      lastScanDate!.month,
      lastScanDate!.day,
    );
    final rollingStart = normalizedLast.subtract(const Duration(days: 1));
    if (scanStartDate != null && rollingStart.isBefore(scanStartDate!)) {
      return scanStartDate;
    }
    return rollingStart;
  }

  /// Merges local and remote (Google Drive) data cleanly so jobs and
  /// email fingerprints created on Windows and Android never overwrite each other,
  /// while honoring deletions and duplicate merges via [deletedJobIds].
  TracklyCloudData mergeWith(TracklyCloudData other) {
    final combinedDeletedIds = <String>{
      ...deletedJobIds,
      ...other.deletedJobIds,
    };

    final mergedJobs = <String, JobApplication>{};
    for (final job in jobs) {
      if (combinedDeletedIds.contains(job.id)) continue;
      mergedJobs[job.id] = job;
    }
    for (final job in other.jobs) {
      if (combinedDeletedIds.contains(job.id)) continue;
      final existing = mergedJobs[job.id];
      mergedJobs[job.id] = existing == null ? job : existing.mergeWith(job);
    }

    final mergedFingerprints = <String, EmailFingerprint>{
      ...fingerprints,
      ...other.fingerprints,
    };

    DateTime? pickEarlier(DateTime? a, DateTime? b) {
      if (a == null) return b;
      if (b == null) return a;
      return a.isBefore(b) ? a : b;
    }

    DateTime? pickLater(DateTime? a, DateTime? b) {
      if (a == null) return b;
      if (b == null) return a;
      return a.isAfter(b) ? a : b;
    }

    final sortedJobs = mergedJobs.values.toList()
      ..sort((a, b) => b.lastUpdated.compareTo(a.lastUpdated));

    return TracklyCloudData(
      schemaVersion: currentSchemaVersion,
      scanStartDate: pickEarlier(scanStartDate, other.scanStartDate),
      lastScanDate: pickLater(lastScanDate, other.lastScanDate),
      updatedAt: updatedAt.isAfter(other.updatedAt) ? updatedAt : other.updatedAt,
      jobs: sortedJobs,
      fingerprints: mergedFingerprints,
      deletedJobIds: combinedDeletedIds,
    );
  }

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        if (scanStartDate != null)
          'scanStartDate': scanStartDate!.toUtc().toIso8601String(),
        if (lastScanDate != null)
          'lastScanDate': lastScanDate!.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'jobs': jobs.map((j) => j.toJson()).toList(),
        'fingerprints':
            fingerprints.map((key, value) => MapEntry(key, value.toJson())),
        if (deletedJobIds.isNotEmpty) 'deletedJobIds': deletedJobIds.toList(),
      };

  factory TracklyCloudData.fromJson(Map<String, dynamic> json) {
    final rawJobs = json['jobs'] as List<dynamic>? ?? const [];
    final rawFingerprints =
        json['fingerprints'] as Map<String, dynamic>? ?? const {};
    final rawDeletedIds = json['deletedJobIds'] as List<dynamic>? ?? const [];

    final parsedFingerprints = <String, EmailFingerprint>{};
    rawFingerprints.forEach((key, value) {
      if (value is Map<String, dynamic>) {
        parsedFingerprints[key] = EmailFingerprint.fromJson(value);
      }
    });

    return TracklyCloudData(
      schemaVersion: json['schemaVersion'] as int? ?? currentSchemaVersion,
      scanStartDate:
          DateTime.tryParse(json['scanStartDate'] as String? ?? '')?.toLocal(),
      lastScanDate:
          DateTime.tryParse(json['lastScanDate'] as String? ?? '')?.toLocal(),
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '')?.toLocal() ??
              DateTime.now(),
      jobs: rawJobs
          .whereType<Map<String, dynamic>>()
          .map(JobApplication.fromJson)
          .toList(),
      fingerprints: parsedFingerprints,
      deletedJobIds: rawDeletedIds.whereType<String>().toSet(),
    );
  }
}
