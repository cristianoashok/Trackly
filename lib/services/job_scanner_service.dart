import '../models/ai_provider.dart';
import '../models/app_data.dart';
import '../models/email_fingerprint.dart';
import '../models/job_application.dart';
import 'ai_classifier_service.dart';
import 'app_logger.dart';
import 'gmail_service.dart';

/// Live progress emitted while scanning Gmail and classifying new emails.
class ScanProgress {
  final int totalListed;
  final int skippedFingerprinted;
  final int ignoredNonJob;
  final int analyzedWithAi;
  final int jobsAdded;
  final int jobsUpdated;
  final String message;

  const ScanProgress({
    this.totalListed = 0,
    this.skippedFingerprinted = 0,
    this.ignoredNonJob = 0,
    this.analyzedWithAi = 0,
    this.jobsAdded = 0,
    this.jobsUpdated = 0,
    this.message = 'Starting scan...',
  });
}

/// Summary returned when a scan completes.
class ScanResult {
  final TracklyCloudData updatedData;
  final DateTime windowStart;
  final DateTime windowEnd;
  final int totalCheckedInWindow;
  final int skippedFingerprinted;
  final int newlyFingerprinted;
  final int jobsAdded;
  final int jobsUpdated;

  const ScanResult({
    required this.updatedData,
    required this.windowStart,
    required this.windowEnd,
    required this.totalCheckedInWindow,
    required this.skippedFingerprinted,
    required this.newlyFingerprinted,
    required this.jobsAdded,
    required this.jobsUpdated,
  });
}

/// Thrown when the user taps Stop while an email scan is running.
class ScanCancelledException implements Exception {
  const ScanCancelledException();

  @override
  String toString() => 'Scan stopped by user.';
}

/// Thrown when a scan is interrupted mid-way after saving partial progress.
class ScanInterruptedException implements Exception {
  final Object cause;
  final int newlyFingerprinted;
  final int jobsAdded;
  final int jobsUpdated;
  final int remainingEmails;

  const ScanInterruptedException({
    required this.cause,
    required this.newlyFingerprinted,
    required this.jobsAdded,
    required this.jobsUpdated,
    required this.remainingEmails,
  });

  @override
  String toString() => cause.toString();
}

/// Coordinates rolling-window Gmail queries, SHA-256 email fingerprinting,
/// AI email classification, and smart job matching/updating.
class JobScannerService {
  final GmailService _gmailService;
  final AiClassifierService _aiClassifier;
  final Duration batchPause;

  JobScannerService({
    GmailService? gmailService,
    AiClassifierService? aiClassifier,
    this.batchPause = const Duration(milliseconds: 200),
  })  : _gmailService = gmailService ?? GmailService(),
        _aiClassifier = aiClassifier ?? AiClassifierService();

  Future<ScanResult> runScan({
    required String accessToken,
    required TracklyCloudData currentData,
    required AiProviderType aiProvider,
    required String apiKey,
    String copilotEndpoint = '',
    DateTime? nowOverride,
    void Function(ScanProgress progress)? onProgress,
    Future<void> Function(TracklyCloudData partialData)? onCheckpoint,
    bool Function()? isCancelled,
  }) async {
    final now = nowOverride ?? DateTime.now();
    final effectiveStart = currentData.computeEffectiveQueryStartDate();
    if (effectiveStart == null) {
      throw StateError(
        'Scan start date is not set yet. Please pick when you started applying.',
      );
    }

    final normalizedStart = DateTime(
      effectiveStart.year,
      effectiveStart.month,
      effectiveStart.day,
    );

    onProgress?.call(const ScanProgress(
      message: 'Checking Gmail for new emails...',
    ));

    AppLogger.instance.info(
      LogCategory.gmail,
      'Listing Gmail messages after ${normalizedStart.toIso8601String().substring(0, 10)} '
      '(provider=${aiProvider.name}, existingFingerprints=${currentData.fingerprints.length})',
    );

    final messageIds = await _gmailService.listMessageIds(
      accessToken: accessToken,
      effectiveStartDate: normalizedStart,
    );

    AppLogger.instance.info(
      LogCategory.gmail,
      'Gmail returned ${messageIds.length} candidate message IDs in window.',
    );

    final workingJobs = List<JobApplication>.from(currentData.jobs);
    final workingFingerprints =
        Map<String, EmailFingerprint>.from(currentData.fingerprints);
    final trackedThreadIds = workingJobs
        .map((j) => j.sourceThreadId)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();

    int skippedFingerprinted = 0;
    int ignoredNonJob = 0;
    int analyzedWithAi = 0;
    int jobsAdded = 0;
    int jobsUpdated = 0;
    int newlyFingerprinted = 0;

    // Process oldest -> newest so timeline updates (Applied -> Test -> Interview)
    // land in natural chronological order.
    final unprintedIds = <String>[];
    for (final messageId in messageIds.reversed) {
      if (workingFingerprints.containsKey(messageId)) {
        skippedFingerprinted++;
      } else {
        unprintedIds.add(messageId);
      }
    }

    if (skippedFingerprinted > 0) {
      onProgress?.call(ScanProgress(
        totalListed: messageIds.length,
        skippedFingerprinted: skippedFingerprinted,
        message: 'Skipped $skippedFingerprinted already-fingerprinted emails...',
      ));
    }

    const fetchBatchSize = 3;
    final classifyBatchSize = aiProvider == AiProviderType.rulesOnly ? 1 : 3;
    final pendingAiCandidates = <GmailMessageData>[];

    Future<void> saveCheckpointIfNeeded() async {
      if (onCheckpoint != null && newlyFingerprinted > 0) {
        workingJobs.sort((a, b) => b.lastUpdated.compareTo(a.lastUpdated));
        await onCheckpoint(
          currentData.copyWith(
            updatedAt: DateTime.now(),
            jobs: List<JobApplication>.from(workingJobs),
            fingerprints:
                Map<String, EmailFingerprint>.from(workingFingerprints),
          ),
        );
      }
    }

    Future<void> flushAiCandidates() async {
      if (pendingAiCandidates.isEmpty) return;
      final batch = List<GmailMessageData>.from(pendingAiCandidates);
      pendingAiCandidates.clear();

      analyzedWithAi += batch.length;
      onProgress?.call(ScanProgress(
        totalListed: messageIds.length,
        skippedFingerprinted: skippedFingerprinted,
        ignoredNonJob: ignoredNonJob,
        analyzedWithAi: analyzedWithAi,
        jobsAdded: jobsAdded,
        jobsUpdated: jobsUpdated,
        message:
            'Analyzing ${batch.length} candidate email(s) with ${aiProvider.displayName}...',
      ));

      final classifications = await _aiClassifier.classifyEmailBatch(
        emails: batch,
        provider: aiProvider,
        apiKey: apiKey,
        copilotEndpoint: copilotEndpoint,
      );

      for (final email in batch) {
        final hash = EmailFingerprint.computeHash(
          messageId: email.id,
          subject: email.subject,
          internalDateMs: email.internalDateMs,
        );
        final result = classifications[email.id];
        if (result == null ||
            !result.isJobEmail ||
            result.company.trim().isEmpty) {
          workingFingerprints[email.id] = EmailFingerprint(
            messageId: email.id,
            contentHash: hash,
            scannedAt: now,
            outcome: FingerprintOutcome.ignored,
          );
          newlyFingerprinted++;
          ignoredNonJob++;
          continue;
        }

        final cleanResultRole = JobApplication.sanitizeRole(result.role);
        final matchIndex = _findMatchingJobIndex(
          jobs: workingJobs,
          threadId: email.threadId,
          company: result.company,
          role: cleanResultRole,
        );

        late final String matchedJobId;
        if (matchIndex >= 0) {
          final existing = workingJobs[matchIndex];
          matchedJobId = existing.id;
          workingJobs[matchIndex] = _applyEmailUpdate(
            existing: existing,
            email: email,
            classification: result,
          );
          jobsUpdated++;
        } else {
          matchedJobId = 'job_${email.id}';
          final newJob = JobApplication(
            id: matchedJobId,
            company: result.company.trim(),
            role: cleanResultRole,
            status: result.status,
            appliedDate: email.receivedAt,
            lastUpdated: email.receivedAt,
            latestNote: result.summary.isNotEmpty
                ? result.summary
                : 'Status: ${result.status.label}',
            companyDomain: JobApplication.inferCompanyDomain(
              result.company,
              emailFrom: email.from,
            ),
            nextDeadline: result.nextDeadline,
            nextDeadlineLabel: result.deadlineLabel,
            meetingUrl: result.meetingUrl,
            recruiterName: result.recruiterName,
            recruiterEmail: result.recruiterEmail,
            portalUrl: result.portalUrl,
            sourceThreadId: email.threadId,
            lastEmailSubject: email.subject,
            timeline: [
              JobTimelineEvent(
                status: result.status,
                date: email.receivedAt,
                note: result.summary,
                evidenceQuote: result.evidenceQuote.isNotEmpty
                    ? result.evidenceQuote
                    : null,
                emailSubject: email.subject,
                emailId: email.id,
              ),
            ],
          );
          workingJobs.add(newJob);
          if (email.threadId.isNotEmpty) {
            trackedThreadIds.add(email.threadId);
          }
          jobsAdded++;
        }

        workingFingerprints[email.id] = EmailFingerprint(
          messageId: email.id,
          contentHash: hash,
          scannedAt: now,
          outcome: FingerprintOutcome.processed,
          matchedJobId: matchedJobId,
        );
        newlyFingerprinted++;
      }

      await saveCheckpointIfNeeded();
    }

    try {
      if (isCancelled?.call() == true) {
        throw const ScanCancelledException();
      }
      for (var start = 0; start < unprintedIds.length; start += fetchBatchSize) {
        if (isCancelled?.call() == true) {
          throw const ScanCancelledException();
        }
        final end = (start + fetchBatchSize > unprintedIds.length)
            ? unprintedIds.length
            : start + fetchBatchSize;
        final batchIds = unprintedIds.sublist(start, end);

        onProgress?.call(ScanProgress(
          totalListed: messageIds.length,
          skippedFingerprinted: skippedFingerprinted,
          ignoredNonJob: ignoredNonJob,
          analyzedWithAi: analyzedWithAi,
          jobsAdded: jobsAdded,
          jobsUpdated: jobsUpdated,
          message:
              'Fetching emails ${start + 1}–$end of ${unprintedIds.length} new...',
        ));

        final emails = await _gmailService.fetchMessagesBatch(
          accessToken: accessToken,
          messageIds: batchIds,
        );
        if (isCancelled?.call() == true) {
          throw const ScanCancelledException();
        }

        var ignoredInBatch = false;
        for (final email in emails) {
          final hash = EmailFingerprint.computeHash(
            messageId: email.id,
            subject: email.subject,
            internalDateMs: email.internalDateMs,
          );

          // Respect exact local start date boundary or purely outgoing SENT messages.
          if (email.receivedAt.isBefore(normalizedStart) || email.isSentOnly) {
            workingFingerprints[email.id] = EmailFingerprint(
              messageId: email.id,
              contentHash: hash,
              scannedAt: now,
              outcome: FingerprintOutcome.ignored,
            );
            newlyFingerprinted++;
            ignoredNonJob++;
            ignoredInBatch = true;
            continue;
          }

          if (!GmailService.looksPotentiallyJobRelated(
            email,
            trackedThreadIds: trackedThreadIds,
          )) {
            workingFingerprints[email.id] = EmailFingerprint(
              messageId: email.id,
              contentHash: hash,
              scannedAt: now,
              outcome: FingerprintOutcome.ignored,
            );
            newlyFingerprinted++;
            ignoredNonJob++;
            ignoredInBatch = true;
            continue;
          }

          pendingAiCandidates.add(email);
        }

        if (pendingAiCandidates.length >= classifyBatchSize) {
          await flushAiCandidates();
        } else if (ignoredInBatch) {
          await saveCheckpointIfNeeded();
        }

        if (batchPause > Duration.zero && end < unprintedIds.length) {
          if (isCancelled?.call() == true) {
            throw const ScanCancelledException();
          }
          await Future<void>.delayed(batchPause);
        }
      }

      if (pendingAiCandidates.isNotEmpty) {
        if (isCancelled?.call() == true) {
          throw const ScanCancelledException();
        }
        await flushAiCandidates();
      }
    } catch (e) {
      AppLogger.instance.error(
        LogCategory.gmail,
        'Scan interrupted after $newlyFingerprinted fingerprinted emails ($jobsAdded added, $jobsUpdated updated): $e',
      );
      if (onCheckpoint != null && newlyFingerprinted > 0) {
        workingJobs.sort((a, b) => b.lastUpdated.compareTo(a.lastUpdated));
        await onCheckpoint(
          currentData.copyWith(
            updatedAt: DateTime.now(),
            jobs: workingJobs,
            fingerprints: workingFingerprints,
          ),
        );
      }
      if (e is AiConfigurationException) rethrow;
      final remaining = unprintedIds.length - newlyFingerprinted;
      throw ScanInterruptedException(
        cause: e,
        newlyFingerprinted: newlyFingerprinted,
        jobsAdded: jobsAdded,
        jobsUpdated: jobsUpdated,
        remainingEmails: remaining < 0 ? 0 : remaining,
      );
    }

    workingJobs.sort((a, b) => b.lastUpdated.compareTo(a.lastUpdated));

    final updatedData = currentData.copyWith(
      lastScanDate: DateTime(now.year, now.month, now.day),
      updatedAt: now,
      jobs: workingJobs,
      fingerprints: workingFingerprints,
    );

    AppLogger.instance.info(
      LogCategory.gmail,
      'Scan summary: checked=${messageIds.length}, skippedFingerprinted=$skippedFingerprinted, '
      'ignored=$ignoredNonJob, aiAnalyzed=$analyzedWithAi, added=$jobsAdded, updated=$jobsUpdated',
    );

    return ScanResult(
      updatedData: updatedData,
      windowStart: normalizedStart,
      windowEnd: now,
      totalCheckedInWindow: messageIds.length,
      skippedFingerprinted: skippedFingerprinted,
      newlyFingerprinted: newlyFingerprinted,
      jobsAdded: jobsAdded,
      jobsUpdated: jobsUpdated,
    );
  }

  static JobApplication _applyEmailUpdate({
    required JobApplication existing,
    required GmailMessageData email,
    required AiEmailClassification classification,
  }) {
    final alreadyHasEvent =
        existing.timeline.any((event) => event.emailId == email.id);
    final updatedTimeline = List<JobTimelineEvent>.from(existing.timeline);
    if (!alreadyHasEvent) {
      updatedTimeline.add(
        JobTimelineEvent(
          status: classification.status,
          date: email.receivedAt,
          note: classification.summary,
          evidenceQuote: classification.evidenceQuote.isNotEmpty
              ? classification.evidenceQuote
              : null,
          emailSubject: email.subject,
          emailId: email.id,
        ),
      );
      updatedTimeline.sort((a, b) => a.date.compareTo(b.date));
    }

    final isNewerEmail = email.receivedAt.isAfter(existing.lastUpdated);
    final incomingRank = classification.status.progressionRank;
    final existingRank = existing.status.progressionRank;
    final reopensRejected = existing.status == JobStatus.rejected &&
        isNewerEmail &&
        (classification.status == JobStatus.interview ||
            classification.status == JobStatus.offer);
    final shouldAdvanceStatus =
        incomingRank >= existingRank || reopensRejected;

    final nextStatus =
        shouldAdvanceStatus ? classification.status : existing.status;

    final incomingCleanRole = JobApplication.sanitizeRole(classification.role);
    final nextRole = JobApplication.isPlaceholderRole(existing.role) &&
            !JobApplication.isPlaceholderRole(incomingCleanRole)
        ? incomingCleanRole
        : existing.role;

    return existing.copyWith(
      role: nextRole,
      status: nextStatus,
      appliedDate: email.receivedAt.isBefore(existing.appliedDate)
          ? email.receivedAt
          : existing.appliedDate,
      lastUpdated: isNewerEmail ? email.receivedAt : existing.lastUpdated,
      latestNote:
          (isNewerEmail || shouldAdvanceStatus) && classification.summary.isNotEmpty
              ? classification.summary
              : existing.latestNote,
      companyDomain: existing.companyDomain ??
          JobApplication.inferCompanyDomain(
            existing.company,
            emailFrom: email.from,
          ),
      nextDeadline: classification.nextDeadline ?? existing.nextDeadline,
      nextDeadlineLabel:
          classification.deadlineLabel ?? existing.nextDeadlineLabel,
      meetingUrl: classification.meetingUrl ?? existing.meetingUrl,
      recruiterName: classification.recruiterName ?? existing.recruiterName,
      recruiterEmail: classification.recruiterEmail ?? existing.recruiterEmail,
      portalUrl: classification.portalUrl ?? existing.portalUrl,
      sourceThreadId: existing.sourceThreadId ?? email.threadId,
      lastEmailSubject:
          isNewerEmail ? email.subject : existing.lastEmailSubject,
      timeline: updatedTimeline,
    );
  }

  static int _findMatchingJobIndex({
    required List<JobApplication> jobs,
    required String threadId,
    required String company,
    required String role,
  }) {
    if (threadId.isNotEmpty) {
      final byThread = jobs.indexWhere((j) => j.sourceThreadId == threadId);
      if (byThread >= 0) return byThread;
    }

    final targetCompany = _normalizeCompany(company);
    final cleanRole = JobApplication.sanitizeRole(role);
    final hasSpecificIncomingRole = !JobApplication.isPlaceholderRole(cleanRole);
    if (targetCompany.isEmpty) return -1;

    final companyMatches = <int>[];
    for (var i = 0; i < jobs.length; i++) {
      final jobCompany = _normalizeCompany(jobs[i].company);
      if (_companiesMatch(jobCompany, targetCompany)) {
        companyMatches.add(i);
      }
    }

    if (companyMatches.isEmpty) return -1;

    if (hasSpecificIncomingRole) {
      for (final idx in companyMatches) {
        if (_rolesCompatible(jobs[idx].role, cleanRole)) {
          return idx;
        }
      }
      // Match an existing placeholder card ("General Role") if one exists,
      // otherwise keep distinct specific roles at the same company separate.
      for (final idx in companyMatches) {
        if (JobApplication.isPlaceholderRole(jobs[idx].role)) {
          return idx;
        }
      }
      return -1;
    }

    // Generic-role update (e.g., polite company-wide rejection email):
    // prefer an open/non-rejected application at that company first.
    for (final idx in companyMatches) {
      if (jobs[idx].status != JobStatus.rejected) {
        return idx;
      }
    }
    return companyMatches.first;
  }

  static bool _companiesMatch(String a, String b) {
    if (a.isEmpty || b.isEmpty) return false;
    if (a == b) return true;
    final shorter = a.length <= b.length ? a : b;
    final longer = a.length <= b.length ? b : a;
    return shorter.length >= 5 && longer.contains(shorter);
  }

  static bool _rolesCompatible(String existingRole, String incomingRole) {
    final normA = _normalize(JobApplication.sanitizeRole(existingRole));
    final normB = _normalize(JobApplication.sanitizeRole(incomingRole));
    if (normA.isEmpty || normB.isEmpty) return false;
    if (normA == normB) return true;
    final shorter = normA.length <= normB.length ? normA : normB;
    final longer = normA.length <= normB.length ? normB : normA;
    if (shorter.length >= 5 && longer.contains(shorter)) return true;

    final tokensA = _meaningfulRoleTokens(existingRole);
    final tokensB = _meaningfulRoleTokens(incomingRole);
    if (tokensA.isEmpty || tokensB.isEmpty) return false;
    final overlap = tokensA.intersection(tokensB).length;
    final minLen =
        tokensA.length < tokensB.length ? tokensA.length : tokensB.length;
    return overlap >= 2 && overlap == minLen;
  }

  static Set<String> _meaningfulRoleTokens(String role) {
    const stopWords = {'the', 'a', 'an', 'and', 'or', 'of', 'for', 'at', 'in', 'to'};
    return role
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.length >= 2 && !stopWords.contains(t))
        .toSet();
  }

  static String _normalizeCompany(String input) {
    final withoutSuffix = input.toLowerCase().replaceAll(
          RegExp(
            r'\b(inc|llc|ltd|corp|corporation|group|holdings|technologies|technology|solutions|co|gmbh|plc|lp|llp)\b\.?',
          ),
          '',
        );
    final collapsed = _normalize(withoutSuffix);
    return collapsed.isNotEmpty ? collapsed : _normalize(input);
  }

  static String _normalize(String input) {
    return input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
  }
}
