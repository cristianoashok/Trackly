import 'package:material_ui/material_ui.dart';

/// Status stages for a tracked job application.
enum JobStatus {
  applied,
  test,
  interview,
  offer,
  rejected;

  String get label {
    switch (this) {
      case JobStatus.applied:
        return 'Applied';
      case JobStatus.test:
        return 'Test';
      case JobStatus.interview:
        return 'Interview';
      case JobStatus.offer:
        return 'Offer';
      case JobStatus.rejected:
        return 'Rejected';
    }
  }

  Color get color {
    switch (this) {
      case JobStatus.applied:
        return const Color(0xFF2563EB); // Blue
      case JobStatus.test:
        return const Color(0xFFD97706); // Amber
      case JobStatus.interview:
        return const Color(0xFF7C3AED); // Purple
      case JobStatus.offer:
        return const Color(0xFF16A34A); // Green
      case JobStatus.rejected:
        return const Color(0xFFDC2626); // Red
    }
  }

  Color get backgroundColor => color.withValues(alpha: 0.12);

  IconData get icon {
    switch (this) {
      case JobStatus.applied:
        return Icons.send_rounded;
      case JobStatus.test:
        return Icons.assignment_rounded;
      case JobStatus.interview:
        return Icons.groups_rounded;
      case JobStatus.offer:
        return Icons.celebration_rounded;
      case JobStatus.rejected:
        return Icons.cancel_outlined;
    }
  }

  /// Progression order used to avoid accidentally regressing an Offer/Interview
  /// back to Applied if an older confirmation email arrives late.
  int get progressionRank {
    switch (this) {
      case JobStatus.applied:
        return 1;
      case JobStatus.test:
        return 2;
      case JobStatus.interview:
        return 3;
      case JobStatus.offer:
        return 4;
      case JobStatus.rejected:
        return 5;
    }
  }

  static JobStatus fromString(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    if (normalized.contains('offer')) return JobStatus.offer;
    if (normalized.contains('interview')) return JobStatus.interview;
    if (normalized.contains('test') ||
        normalized.contains('assessment') ||
        normalized.contains('challenge')) {
      return JobStatus.test;
    }
    if (normalized.contains('reject') || normalized.contains('declin')) {
      return JobStatus.rejected;
    }
    return JobStatus.applied;
  }
}

/// One milestone event in a job application's timeline.
class JobTimelineEvent {
  final JobStatus status;
  final DateTime date;
  final String note;
  final String? evidenceQuote;
  final String? emailSubject;
  final String? emailId;

  /// True for a "you finished this step" mark the user added (e.g.
  /// "Assessment 1 taken"), not an email. While it is the newest event the
  /// job waits for its result; any later email makes the job active again.
  final bool done;

  const JobTimelineEvent({
    required this.status,
    required this.date,
    required this.note,
    this.evidenceQuote,
    this.emailSubject,
    this.emailId,
    this.done = false,
  });

  Map<String, dynamic> toJson() => {
        'status': status.name,
        'date': date.toUtc().toIso8601String(),
        'note': note,
        if (evidenceQuote != null && evidenceQuote!.isNotEmpty)
          'evidenceQuote': evidenceQuote,
        if (emailSubject != null) 'emailSubject': emailSubject,
        if (emailId != null) 'emailId': emailId,
        if (done) 'done': true,
      };

  factory JobTimelineEvent.fromJson(Map<String, dynamic> json) {
    return JobTimelineEvent(
      status: JobStatus.fromString(json['status'] as String?),
      date: DateTime.tryParse(json['date'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
      note: (json['note'] as String? ?? '').trim(),
      evidenceQuote: (json['evidenceQuote'] as String?)?.trim(),
      emailSubject: json['emailSubject'] as String?,
      emailId: json['emailId'] as String?,
      done: json['done'] == true,
    );
  }
}

/// A single tracked job application and its update history.
class JobApplication {
  final String id;
  final String company;
  final String role;
  final JobStatus status;
  final DateTime appliedDate;
  final DateTime lastUpdated;
  final String latestNote;
  final String personalNotes;
  final bool isPriority;
  final DateTime? deletedAt;
  final String? companyDomain;
  final DateTime? nextDeadline;
  final String? nextDeadlineLabel;
  final String? meetingUrl;
  final String? recruiterName;
  final String? recruiterEmail;
  final String? portalUrl;
  final String? sourceThreadId;
  final String? lastEmailSubject;
  final List<JobTimelineEvent> timeline;

  const JobApplication({
    required this.id,
    required this.company,
    required this.role,
    required this.status,
    required this.appliedDate,
    required this.lastUpdated,
    required this.latestNote,
    this.personalNotes = '',
    this.isPriority = false,
    this.deletedAt,
    this.companyDomain,
    this.nextDeadline,
    this.nextDeadlineLabel,
    this.meetingUrl,
    this.recruiterName,
    this.recruiterEmail,
    this.portalUrl,
    this.sourceThreadId,
    this.lastEmailSubject,
    this.timeline = const [],
  });

  JobApplication copyWith({
    String? id,
    String? company,
    String? role,
    JobStatus? status,
    DateTime? appliedDate,
    DateTime? lastUpdated,
    String? latestNote,
    String? personalNotes,
    bool? isPriority,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    String? companyDomain,
    DateTime? nextDeadline,
    String? nextDeadlineLabel,
    String? meetingUrl,
    String? recruiterName,
    String? recruiterEmail,
    String? portalUrl,
    String? sourceThreadId,
    String? lastEmailSubject,
    List<JobTimelineEvent>? timeline,
  }) {
    return JobApplication(
      id: id ?? this.id,
      company: company ?? this.company,
      role: role ?? this.role,
      status: status ?? this.status,
      appliedDate: appliedDate ?? this.appliedDate,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      latestNote: latestNote ?? this.latestNote,
      personalNotes: personalNotes ?? this.personalNotes,
      isPriority: isPriority ?? this.isPriority,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      companyDomain: companyDomain ?? this.companyDomain,
      nextDeadline: nextDeadline ?? this.nextDeadline,
      nextDeadlineLabel: nextDeadlineLabel ?? this.nextDeadlineLabel,
      meetingUrl: meetingUrl ?? this.meetingUrl,
      recruiterName: recruiterName ?? this.recruiterName,
      recruiterEmail: recruiterEmail ?? this.recruiterEmail,
      portalUrl: portalUrl ?? this.portalUrl,
      sourceThreadId: sourceThreadId ?? this.sourceThreadId,
      lastEmailSubject: lastEmailSubject ?? this.lastEmailSubject,
      timeline: timeline ?? this.timeline,
    );
  }

  /// Merges two versions of the same job (e.g., local vs Google Drive)
  /// keeping the newest status/notes while preserving unique timeline events.
  JobApplication mergeWith(JobApplication other) {
    final newer = other.lastUpdated.isAfter(lastUpdated) ? other : this;
    final older = identical(newer, this) ? other : this;

    final mergedEvents = <String, JobTimelineEvent>{};
    for (final event in [...older.timeline, ...newer.timeline]) {
      final key = event.emailId ??
          '${event.status.name}|${event.date.toUtc().millisecondsSinceEpoch}|${event.note}';
      mergedEvents[key] = event;
    }

    final sortedTimeline = mergedEvents.values.toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    return newer.copyWith(
      appliedDate: appliedDate.isBefore(other.appliedDate)
          ? appliedDate
          : other.appliedDate,
      personalNotes: newer.personalNotes.isNotEmpty
          ? newer.personalNotes
          : older.personalNotes,
      isPriority: isPriority || other.isPriority,
      companyDomain: newer.companyDomain ?? older.companyDomain,
      nextDeadline: newer.nextDeadline ?? older.nextDeadline,
      nextDeadlineLabel: newer.nextDeadlineLabel ?? older.nextDeadlineLabel,
      meetingUrl: newer.meetingUrl ?? older.meetingUrl,
      recruiterName: newer.recruiterName ?? older.recruiterName,
      recruiterEmail: newer.recruiterEmail ?? older.recruiterEmail,
      portalUrl: newer.portalUrl ?? older.portalUrl,
      sourceThreadId: newer.sourceThreadId ?? older.sourceThreadId,
      timeline: sortedTimeline,
    );
  }

  // "Step finished" marks carry emailId 'done:<id>'. Undoing one adds a
  // tombstone 'undo:done:<id>' instead of deleting it, so the undo survives
  // the timeline union when merging with the Google Drive copy.
  static bool _isTombstone(JobTimelineEvent e) =>
      e.emailId?.startsWith('undo:') == true;

  Set<String> get _undoneIds => {
        for (final e in timeline)
          if (_isTombstone(e)) e.emailId!.substring(5),
      };

  /// "Step finished" marks that have not been undone.
  List<JobTimelineEvent> get doneMarks {
    final undone = _undoneIds;
    return timeline
        .where((e) => e.done && !undone.contains(e.emailId))
        .toList();
  }

  /// Timeline as shown to the user (no undo bookkeeping).
  List<JobTimelineEvent> get visibleTimeline {
    final undone = _undoneIds;
    return timeline
        .where((e) =>
            !_isTombstone(e) && !(e.done && undone.contains(e.emailId)))
        .toList();
  }

  /// The newest "step finished" mark, if it is newer than every email event,
  /// i.e. the job is waiting for the result of a test or interview.
  JobTimelineEvent? get waitingSince {
    if (status != JobStatus.test && status != JobStatus.interview) {
      return null;
    }
    JobTimelineEvent? lastDone;
    for (final e in doneMarks) {
      if (lastDone == null || e.date.isAfter(lastDone.date)) lastDone = e;
    }
    if (lastDone == null || lastDone.status != status) return null;
    for (final e in timeline) {
      if (e.done || _isTombstone(e)) continue;
      if (!lastDone.date.isAfter(e.date)) return null;
    }
    return lastDone;
  }

  bool get isWaitingForResult => waitingSince != null;

  /// How many times a step of [s] has been marked finished.
  int doneCount(JobStatus s) => doneMarks.where((e) => e.status == s).length;

  /// Round number of the current test/interview: Assessment 1, 2, 3...
  /// While waiting, this is the round that was just finished.
  int get currentRound =>
      isWaitingForResult ? doneCount(status) : doneCount(status) + 1;

  /// "Assessment" for tests, "Interview" for interviews.
  String get stageName =>
      status == JobStatus.test ? 'Assessment' : status.label;

  /// Derives a likely official website domain for logo lookup from a sender
  /// email address or clean company name.
  static String? inferCompanyDomain(String company, {String? emailFrom}) {
    const genericHosts = {
      'gmail.com',
      'yahoo.com',
      'outlook.com',
      'hotmail.com',
      'myworkday.com',
      'workday.com',
      'greenhouse.io',
      'greenhouse-mail.io',
      'lever.co',
      'hire.lever.co',
      'icims.com',
      'smartrecruiters.com',
      'ashbyhq.com',
      'taleo.net',
      'bamboohr.com',
      'linkedin.com',
      'indeed.com',
      'workablemail.com',
      'workable.com',
      'jobvite.com',
      'successfactors.com',
      'wellfound.com',
      'ziprecruiter.com',
      'handshake.com',
      'joinhandshake.com',
      'gem.com',
      'rippling.com',
      'oraclecloud.com',
      'recruitee.com',
      'jazzhr.com',
      'jobscore.com',
      'phenom.com',
      'avature.net',
      'dayforcehcm.com',
    };

    if (emailFrom != null && emailFrom.isNotEmpty) {
      final addrMatch =
          RegExp(r'([a-zA-Z0-9._%+-]+)@([a-zA-Z0-9.-]+\.[a-zA-Z]{2,})')
              .firstMatch(emailFrom);
      if (addrMatch != null) {
        final local = addrMatch.group(1)!.toLowerCase();
        var host = addrMatch.group(2)!.toLowerCase();
        if (host.startsWith('mail.') || host.startsWith('careers.')) {
          host = host.substring(host.indexOf('.') + 1);
        }
        final isGeneric = genericHosts.any(
          (g) => host == g || host.endsWith('.$g'),
        );
        if (!isGeneric) return host;
        if (host.contains('myworkday') &&
            local.length >= 2 &&
            RegExp(r'^[a-z0-9]+$').hasMatch(local)) {
          return '$local.com';
        }
      }
    }

    final cleaned = company
        .toLowerCase()
        .replaceAll(
          RegExp(
            r'\b(inc|llc|ltd|corp|corporation|group|holdings|technologies|technology|solutions|co)\b\.?',
          ),
          '',
        )
        .replaceAll(RegExp(r'[^a-z0-9]'), '')
        .trim();
    if (cleaned.length < 2) return null;
    return '$cleaned.com';
  }

  /// Normalizes placeholder role labels ("the position", "unknown", empty)
  /// into `'General Role'` so real job titles are never polluted.
  static String sanitizeRole(String raw) {
    final trimmed = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (trimmed.isEmpty) return 'General Role';
    final lower = trimmed.toLowerCase();
    const placeholders = {
      'general role',
      'unknown',
      'unknown role',
      'position',
      'the position',
      'this position',
      'role',
      'the role',
      'this role',
      'job',
      'the job',
      'n/a',
      'na',
      'none',
      'not specified',
    };
    if (placeholders.contains(lower)) return 'General Role';
    return trimmed;
  }

  static bool isPlaceholderRole(String role) =>
      sanitizeRole(role) == 'General Role';

  Map<String, dynamic> toJson() => {
        'id': id,
        'company': company,
        'role': role,
        'status': status.name,
        'appliedDate': appliedDate.toUtc().toIso8601String(),
        'lastUpdated': lastUpdated.toUtc().toIso8601String(),
        'latestNote': latestNote,
        'personalNotes': personalNotes,
        if (isPriority) 'isPriority': true,
        if (deletedAt != null) 'deletedAt': deletedAt!.toUtc().toIso8601String(),
        if (companyDomain != null && companyDomain!.isNotEmpty)
          'companyDomain': companyDomain,
        if (nextDeadline != null)
          'nextDeadline': nextDeadline!.toUtc().toIso8601String(),
        if (nextDeadlineLabel != null && nextDeadlineLabel!.isNotEmpty)
          'nextDeadlineLabel': nextDeadlineLabel,
        if (meetingUrl != null && meetingUrl!.isNotEmpty)
          'meetingUrl': meetingUrl,
        if (recruiterName != null && recruiterName!.isNotEmpty)
          'recruiterName': recruiterName,
        if (recruiterEmail != null && recruiterEmail!.isNotEmpty)
          'recruiterEmail': recruiterEmail,
        if (portalUrl != null && portalUrl!.isNotEmpty)
          'portalUrl': portalUrl,
        if (sourceThreadId != null) 'sourceThreadId': sourceThreadId,
        if (lastEmailSubject != null) 'lastEmailSubject': lastEmailSubject,
        'timeline': timeline.map((e) => e.toJson()).toList(),
      };

  factory JobApplication.fromJson(Map<String, dynamic> json) {
    final rawTimeline = json['timeline'] as List<dynamic>? ?? const [];
    return JobApplication(
      id: json['id'] as String? ?? '',
      company: json['company'] as String? ?? 'Unknown Company',
      role: json['role'] as String? ?? 'Unknown Role',
      status: JobStatus.fromString(json['status'] as String?),
      appliedDate:
          DateTime.tryParse(json['appliedDate'] as String? ?? '')?.toLocal() ??
              DateTime.now(),
      lastUpdated:
          DateTime.tryParse(json['lastUpdated'] as String? ?? '')?.toLocal() ??
              DateTime.now(),
      latestNote: json['latestNote'] as String? ?? '',
      personalNotes: json['personalNotes'] as String? ?? '',
      isPriority: json['isPriority'] == true,
      deletedAt:
          DateTime.tryParse(json['deletedAt'] as String? ?? '')?.toLocal(),
      companyDomain: json['companyDomain'] as String?,
      nextDeadline:
          DateTime.tryParse(json['nextDeadline'] as String? ?? '')?.toLocal(),
      nextDeadlineLabel: json['nextDeadlineLabel'] as String?,
      meetingUrl: json['meetingUrl'] as String?,
      recruiterName: json['recruiterName'] as String?,
      recruiterEmail: json['recruiterEmail'] as String?,
      portalUrl: json['portalUrl'] as String?,
      sourceThreadId: json['sourceThreadId'] as String?,
      lastEmailSubject: json['lastEmailSubject'] as String?,
      timeline: rawTimeline
          .whereType<Map<String, dynamic>>()
          .map(JobTimelineEvent.fromJson)
          .toList(),
    );
  }
}
