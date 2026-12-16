import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../config/app_oauth_config.dart';
import '../models/ai_provider.dart';
import '../models/app_data.dart';
import '../models/email_fingerprint.dart';
import '../models/job_application.dart';
import '../services/ai_classifier_service.dart';
import '../services/app_logger.dart';
import '../services/auth_service.dart';
import '../services/background_sync_service.dart';
import '../services/drive_sync_service.dart';
import '../services/gmail_service.dart';
import '../services/job_scanner_service.dart';
import '../services/settings_service.dart';

enum ScanTriggerResult {
  completed,
  needsStartDate,
  needsSignIn,
  needsAiNotice,
  failed,
}

/// Central app state controller coordinating UI, local storage,
/// Google Auth, Google Drive sync, and the Gmail + AI scanner.
class TracklyController extends ChangeNotifier {
  final SettingsService _settings;
  final AuthService _auth;
  final DriveSyncService _drive;
  final JobScannerService _scanner;

  TracklyController({
    SettingsService? settings,
    AuthService? auth,
    DriveSyncService? drive,
    JobScannerService? scanner,
  }) : this._internal(settings ?? SettingsService(), auth, drive, scanner);

  TracklyController._internal(
    this._settings,
    AuthService? auth,
    DriveSyncService? drive,
    JobScannerService? scanner,
  )   : _auth = auth ?? AuthService(settings: _settings),
        _drive = drive ?? DriveSyncService(),
        _scanner = scanner ?? JobScannerService();

  TracklyCloudData data = TracklyCloudData.empty();
  GoogleUserProfile? user;
  AiProviderType selectedProvider = AiProviderType.gemini;
  final Map<AiProviderType, String> apiKeys = {};

  /// AI providers the user agreed to send candidate job emails to.
  final Set<AiProviderType> aiNoticeAccepted = {};

  /// Saved UI preferences (applied by main.dart after [initialize]).
  bool boardViewPref = false;
  bool calmModePref = false;
  String googleClientId = '';
  String googleClientSecret = '';
  String copilotEndpoint = '';

  bool isInitialized = false;
  bool isSigningIn = false;
  bool isSyncing = false;
  bool isScanning = false;
  bool isStoppingScan = false;
  bool autoScanEnabled = false;
  int autoScanIntervalMinutes = 30;
  ScanProgress? scanProgress;
  DateTime? lastSyncedAt;
  String? statusMessage;
  String? errorMessage;

  bool _scanCancelRequested = false;
  Timer? _autoScanTimer;

  @override
  void dispose() {
    _autoScanTimer?.cancel();
    _progressTimer?.cancel();
    super.dispose();
  }

  Future<void> initialize() async {
    final loaded = await _settings.loadCloudData();
    data = loaded.purgeExpiredTrash();
    if (data.trashedJobs.length != loaded.trashedJobs.length) {
      await _settings.saveCloudData(data);
    }
    selectedProvider = await _settings.loadSelectedAiProvider();
    for (final provider in AiProviderType.values) {
      apiKeys[provider] = await _settings.loadApiKey(provider);
    }
    aiNoticeAccepted
      ..clear()
      ..addAll(await _settings.loadAiNoticeAccepted());
    await loadUiPrefs();
    googleClientId = await _settings.loadGoogleClientId();
    googleClientSecret = await _settings.loadGoogleClientSecret();
    copilotEndpoint = await _settings.loadCopilotEndpoint();
    autoScanEnabled = await _settings.loadAutoScanEnabled();
    autoScanIntervalMinutes = await _settings.loadAutoScanMinutes();
    AppLogger.instance.deepLoggingEnabled =
        await _settings.loadDeepLoggingEnabled();
    user = await _auth.restoreSignedInUser();

    AppLogger.instance.info(
      LogCategory.app,
      'Trackly initialized (jobs=${data.jobs.length}, fingerprints=${data.fingerprints.length}, '
      'signedIn=${user != null}, ai=${selectedProvider.name}, autoScan=$autoScanEnabled/${autoScanIntervalMinutes}m)',
    );

    isInitialized = true;
    notifyListeners();

    if (user != null) {
      await syncWithDrive(silent: true);
    }
    _restartAutoScanTimer();
  }

  String get activeApiKey => apiKeys[selectedProvider] ?? '';

  // Scan progress arrives for every email; redrawing the whole app that often
  // makes the screen stutter, so progress repaints at most ~4 times a second.
  Timer? _progressTimer;
  DateTime _lastProgressNotify = DateTime.fromMillisecondsSinceEpoch(0);

  void _notifyProgress() {
    const gap = Duration(milliseconds: 250);
    final now = DateTime.now();
    if (now.difference(_lastProgressNotify) >= gap) {
      _lastProgressNotify = now;
      notifyListeners();
      return;
    }
    _progressTimer ??= Timer(gap, () {
      _progressTimer = null;
      _lastProgressNotify = DateTime.now();
      notifyListeners();
    });
  }

  /// True when a scan would send emails to an AI provider the user has not
  /// yet agreed to (see the AI data notice).
  bool needsAiNoticeFor(AiProviderType provider) =>
      provider.requiresApiKey && !aiNoticeAccepted.contains(provider);

  bool get needsAiNotice =>
      activeApiKey.trim().isNotEmpty && needsAiNoticeFor(selectedProvider);

  Future<void> acceptAiNotice(AiProviderType provider) async {
    if (!provider.requiresApiKey) return;
    aiNoticeAccepted.add(provider);
    await _settings.saveAiNoticeAccepted(aiNoticeAccepted);
    notifyListeners();
  }

  /// Loads saved UI preferences only (quick; no network).
  Future<void> loadUiPrefs() async {
    boardViewPref = await _settings.loadBoardView();
    calmModePref = await _settings.loadCalmMode();
  }

  Future<void> saveBoardViewPref(bool enabled) async {
    boardViewPref = enabled;
    await _settings.saveBoardView(enabled);
  }

  Future<void> saveCalmModePref(bool enabled) async {
    calmModePref = enabled;
    await _settings.saveCalmMode(enabled);
  }

  bool get hasBundledGoogleOAuth => AppOAuthConfig.hasBundledCredentials;

  String get effectiveGoogleClientId => AppOAuthConfig.hasBundledCredentials
      ? AppOAuthConfig.defaultGoogleClientId.trim()
      : googleClientId.trim();

  String get effectiveGoogleClientSecret => AppOAuthConfig.hasBundledCredentials
      ? AppOAuthConfig.defaultGoogleClientSecret.trim()
      : googleClientSecret.trim();

  bool get hasAppOAuthConfigured => effectiveGoogleClientId.isNotEmpty;

  void clearMessages() {
    statusMessage = null;
    errorMessage = null;
    notifyListeners();
  }

  void _restartAutoScanTimer() {
    _autoScanTimer?.cancel();
    _autoScanTimer = null;
    final canRun = autoScanEnabled && user != null && data.scanStartDate != null;
    BackgroundSyncService.schedulePeriodicScan(
      enabled: canRun,
      intervalMinutes: autoScanIntervalMinutes,
    );
    if (!canRun) {
      return;
    }
    _autoScanTimer = Timer.periodic(
      Duration(minutes: autoScanIntervalMinutes),
      (_) {
        if (!isScanning &&
            !isSigningIn &&
            user != null &&
            data.scanStartDate != null) {
          AppLogger.instance.info(
            LogCategory.gmail,
            'Running scheduled auto-scan (${autoScanIntervalMinutes}m interval)...',
          );
          scanEmails();
        }
      },
    );
  }

  Future<void> setAutoScan({bool? enabled, int? intervalMinutes}) async {
    if (enabled != null) {
      autoScanEnabled = enabled;
      await _settings.saveAutoScanEnabled(enabled);
      if (enabled) {
        await BackgroundSyncService.requestNotificationPermission();
      }
    }
    if (intervalMinutes != null) {
      autoScanIntervalMinutes = intervalMinutes.clamp(5, 1440);
      await _settings.saveAutoScanMinutes(autoScanIntervalMinutes);
    }
    _restartAutoScanTimer();
    notifyListeners();
  }

  void stopScan() {
    if (!isScanning || isStoppingScan) return;
    _scanCancelRequested = true;
    isStoppingScan = true;
    AppLogger.instance.info(
      LogCategory.gmail,
      'Stop scan requested by user; saving checked emails...',
    );
    notifyListeners();
  }

  Future<void> setDeepLoggingEnabled(bool enabled) async {
    AppLogger.instance.deepLoggingEnabled = enabled;
    await _settings.saveDeepLoggingEnabled(enabled);
    AppLogger.instance.info(
      LogCategory.app,
      'Deep logging ${enabled ? "enabled" : "disabled"}.',
    );
    notifyListeners();
  }

  Future<void> saveGoogleCredentials({
    required String clientId,
    required String clientSecret,
  }) async {
    googleClientId = clientId.trim();
    googleClientSecret = clientSecret.trim();
    await _settings.saveGoogleClientId(googleClientId);
    await _settings.saveGoogleClientSecret(googleClientSecret);
    notifyListeners();
  }

  Future<void> setAiProvider(AiProviderType provider) async {
    selectedProvider = provider;
    await _settings.saveSelectedAiProvider(provider);
    notifyListeners();
  }

  Future<void> saveApiKey(AiProviderType provider, String key) async {
    apiKeys[provider] = key.trim();
    await _settings.saveApiKey(provider, key.trim());
    notifyListeners();
  }

  Future<void> clearApiKey(AiProviderType provider) async {
    apiKeys[provider] = '';
    await _settings.saveApiKey(provider, '');
    notifyListeners();
  }

  Future<void> saveCopilotEndpoint(String endpoint) async {
    copilotEndpoint = endpoint.trim();
    await _settings.saveCopilotEndpoint(copilotEndpoint);
    notifyListeners();
  }

  /// Write-only fallback for unconfigured developer builds to load Google OAuth
  /// credentials from a downloaded Google Cloud JSON without ever rendering them.
  Future<void> importGoogleOAuthJson(String rawInput) async {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('OAuth JSON is empty.');
    }
    final decoded = jsonDecode(trimmed) as Map<String, dynamic>;
    final section = (decoded['installed'] ?? decoded['web'] ?? decoded)
        as Map<String, dynamic>;
    final id = (section['client_id'] as String? ?? '').trim();
    final secret = (section['client_secret'] as String? ?? '').trim();
    if (id.isEmpty) {
      throw const FormatException('Could not find "client_id" in JSON.');
    }
    await saveGoogleCredentials(clientId: id, clientSecret: secret);
    AppLogger.instance.info(
      LogCategory.app,
      'Loaded local Google OAuth config for developer build.',
    );
  }

  Future<void> signInWithGoogle() async {
    isSigningIn = true;
    errorMessage = null;
    statusMessage = 'Opening browser for Google Sign-In...';
    notifyListeners();

    try {
      user = await _auth.signIn(
        clientId: effectiveGoogleClientId,
        clientSecret: effectiveGoogleClientSecret,
      );
      statusMessage = 'Signed in as ${user!.email}. Syncing Google Drive...';
      notifyListeners();
      await syncWithDrive(silent: false);
      _restartAutoScanTimer();
    } catch (e) {
      AppLogger.instance.error(LogCategory.oauth, 'signInWithGoogle failed: $e');
      errorMessage = e is TimeoutException
          ? 'Google Sign-In timed out. Please try again.'
          : e.toString().replaceFirst('Exception: ', '');
      statusMessage = null;
    } finally {
      isSigningIn = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    _autoScanTimer?.cancel();
    _autoScanTimer = null;
    await _auth.signOut();
    user = null;
    lastSyncedAt = null;
    statusMessage = 'Signed out of Google.';
    errorMessage = null;
    notifyListeners();
  }

  Future<void> syncWithDrive({bool silent = false}) async {
    if (user == null) return;
    isSyncing = true;
    if (!silent) {
      errorMessage = null;
    }
    notifyListeners();

    try {
      final token = await _auth.getValidAccessToken();
      if (token == null) {
        if (!silent) {
          errorMessage = 'Google session expired. Please sign in again in Settings.';
        }
        return;
      }

      final cachedFileId = await _settings.loadDriveFileId();
      final result = await _drive.sync(
        accessToken: token,
        localData: data,
        cachedFileId: cachedFileId,
      );
      data = result.merged;
      await _settings.saveCloudData(data);
      await _settings.saveDriveFileId(result.fileId);
      lastSyncedAt = DateTime.now();
      if (!silent) {
        statusMessage = 'Synced ${data.jobs.length} jobs with Google Drive.';
      }
    } catch (e) {
      if (!silent) {
        errorMessage = 'Drive sync failed: ${e.toString().replaceFirst('Exception: ', '')}';
      }
    } finally {
      isSyncing = false;
      notifyListeners();
    }
  }

  /// Removes Trackly's saved cloud file (`trackly_data.json`) from Google Drive
  /// (and optionally clears local device data too).
  Future<void> removeSavedDriveData({bool clearLocalCopy = false}) async {
    if (user == null) return;
    isSyncing = true;
    errorMessage = null;
    notifyListeners();

    try {
      final token = await _auth.getValidAccessToken();
      if (token == null) {
        errorMessage = 'Google session expired. Please sign in again.';
        return;
      }

      final deleted = await _drive.deleteDriveDataFile(
        accessToken: token,
        cachedFileId: await _settings.loadDriveFileId(),
      );
      await _settings.saveDriveFileId(null);
      lastSyncedAt = null;

      if (clearLocalCopy) {
        data = TracklyCloudData.empty();
        await _settings.saveCloudData(data);
        _restartAutoScanTimer();
      }

      statusMessage = deleted
          ? (clearLocalCopy
              ? 'Removed saved Trackly data from Google Drive and this device.'
              : 'Removed saved Trackly data from Google Drive.')
          : (clearLocalCopy
              ? 'Cleared local data (no backup found on Google Drive).'
              : 'No saved Trackly data found on Google Drive.');
    } catch (e) {
      errorMessage =
          'Could not remove Drive data: ${e.toString().replaceFirst('Exception: ', '')}';
    } finally {
      isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> setScanStartDate(DateTime date) async {
    final normalized = DateTime(date.year, date.month, date.day);
    data = data.copyWith(
      scanStartDate: normalized,
      updatedAt: DateTime.now(),
    );
    await _settings.saveCloudData(data);
    _restartAutoScanTimer();
    notifyListeners();
    await syncWithDrive(silent: true);
  }

  Future<void> resetScanMemory() async {
    data = data.copyWith(
      clearLastScanDate: true,
      fingerprints: {},
      updatedAt: DateTime.now(),
    );
    await _settings.saveCloudData(data);
    statusMessage = 'Scan memory & fingerprints cleared.';
    notifyListeners();
    await syncWithDrive(silent: true);
  }

  static const _wakelockChannel = MethodChannel('trackly/wakelock');

  Future<void> _setKeepScreenOn(bool enabled) async {
    if (kIsWeb) return;
    try {
      await _wakelockChannel.invokeMethod<void>(
        'setKeepScreenOn',
        {'enabled': enabled},
      );
    } catch (_) {}
  }

  /// Runs the rolling-window email scan + AI classification + Drive sync.
  Future<ScanTriggerResult> scanEmails({DateTime? firstTimeStartDate}) async {
    if (user == null) {
      errorMessage = 'Please sign in with Google in Settings before scanning Gmail.';
      notifyListeners();
      return ScanTriggerResult.needsSignIn;
    }

    if (firstTimeStartDate != null) {
      await setScanStartDate(firstTimeStartDate);
    } else if (data.scanStartDate == null) {
      return ScanTriggerResult.needsStartDate;
    }

    if (needsAiNotice) {
      // Never send email text to an AI provider before the user has agreed.
      errorMessage =
          'Review the AI data notice for ${selectedProvider.displayName} before scanning.';
      AppLogger.instance.warn(
        LogCategory.app,
        'Scan skipped: AI data notice not yet accepted for ${selectedProvider.name}.',
      );
      notifyListeners();
      return ScanTriggerResult.needsAiNotice;
    }

    isScanning = true;
    AppLogger.instance.diag('Scan STARTED (provider ${selectedProvider.name})');
    isStoppingScan = false;
    _scanCancelRequested = false;
    errorMessage = null;
    statusMessage = null;
    scanProgress = const ScanProgress(message: 'Syncing Drive memory first...');
    notifyListeners();
    await _setKeepScreenOn(true);

    try {
      final token = await _auth.getValidAccessToken();
      if (token == null) {
        errorMessage = 'Google session expired. Please sign in again.';
        return ScanTriggerResult.needsSignIn;
      }

      // Always pull Drive fingerprints first so emails scanned on another
      // device (Windows or Android) are skipped automatically.
      final cachedFileId = await _settings.loadDriveFileId();
      try {
        final remote = await _drive.downloadData(
          accessToken: token,
          cachedFileId: cachedFileId,
        );
        if (remote.data != null) {
          data = data.mergeWith(remote.data!);
        }
        if (remote.fileId != null) {
          await _settings.saveDriveFileId(remote.fileId);
        }
      } catch (_) {
        // Proceed with local data if initial pull fails; we'll still try upload after.
      }

      if (_scanCancelRequested) {
        statusMessage = 'Scan stopped.';
        return ScanTriggerResult.completed;
      }

      final previousJobs = List<JobApplication>.from(data.jobs);
      final result = await _scanner.runScan(
        accessToken: token,
        currentData: data,
        aiProvider: selectedProvider,
        apiKey: activeApiKey,
        copilotEndpoint: copilotEndpoint,
        isCancelled: () => _scanCancelRequested,
        onProgress: (progress) {
          final msg = progress.message;
          if (msg != scanProgress?.message) {
            AppLogger.instance.diag(
                'Scan: $msg (checked ${progress.totalListed}, AI ${progress.analyzedWithAi}, '
                '+${progress.jobsAdded}/~${progress.jobsUpdated})');
          }
          scanProgress = progress;
          _notifyProgress();
        },
        onCheckpoint: (partial) async {
          data = partial;
          await _settings.saveCloudData(data);
          notifyListeners();
        },
      );

      data = result.updatedData;
      await _settings.saveCloudData(data);

      final notableUpdates = BackgroundSyncService.filterNotifiableUpdates(
        previousJobs: previousJobs,
        nextJobs: data.jobs,
      );
      if (notableUpdates.isNotEmpty) {
        await BackgroundSyncService.notifyImportantUpdates(notableUpdates);
      }

      var syncedDrive = false;
      try {
        final fileId = await _drive.uploadData(
          accessToken: token,
          data: data,
          existingFileId: await _settings.loadDriveFileId(),
        );
        await _settings.saveDriveFileId(fileId);
        lastSyncedAt = DateTime.now();
        syncedDrive = true;
      } catch (driveError) {
        AppLogger.instance.warn(
          LogCategory.drive,
          'Auto Drive sync after scan failed (kept local copy): $driveError',
        );
      }

      statusMessage = syncedDrive
          ? 'Scan & Drive sync complete: ${result.jobsAdded} added, ${result.jobsUpdated} updated '
            '• Skipped ${result.skippedFingerprinted} fingerprinted.'
          : 'Scan complete (${result.jobsAdded} added, ${result.jobsUpdated} updated). '
            'Saved on device; Drive sync will retry next time.';
      _restartAutoScanTimer();
      return ScanTriggerResult.completed;
    } on AiConfigurationException catch (e) {
      AppLogger.instance.warn(LogCategory.ai, e.message);
      errorMessage = e.message;
      return ScanTriggerResult.failed;
    } on ScanInterruptedException catch (e) {
      await syncWithDrive(silent: true);
      if (e.cause is ScanCancelledException) {
        AppLogger.instance.info(
          LogCategory.gmail,
          'Scan stopped cleanly (${e.jobsAdded} added, ${e.jobsUpdated} updated, ${e.newlyFingerprinted} checked).',
        );
        statusMessage =
            'Scan stopped (${e.jobsAdded} added, ${e.jobsUpdated} updated, '
            '${e.newlyFingerprinted} checked). Saved & synced with Drive.';
        return ScanTriggerResult.completed;
      }
      AppLogger.instance.error(LogCategory.gmail, 'scanEmails interrupted: ${e.cause}');
      final isAiRateLimit = e.cause is AiRateLimitException;
      final isGmailRateLimit = e.cause is GmailRateLimitException ||
          e.cause.toString().toLowerCase().contains('ratelimit') ||
          e.cause.toString().toLowerCase().contains('quota exceeded');
      if (e.newlyFingerprinted > 0 || e.jobsAdded > 0 || e.jobsUpdated > 0) {
        if (isAiRateLimit) {
          statusMessage =
              'Saved ${e.jobsAdded} added, ${e.jobsUpdated} updated (${e.newlyFingerprinted} checked). '
              'About ${e.remainingEmails} emails left. ${e.cause}';
        } else if (isGmailRateLimit) {
          statusMessage =
              'Saved ${e.jobsAdded} added, ${e.jobsUpdated} updated (${e.newlyFingerprinted} checked). '
              'Gmail API limit paused with ~${e.remainingEmails} left — wait ~30s and tap Scan again.';
        } else {
          statusMessage =
              'Saved ${e.jobsAdded} added, ${e.jobsUpdated} updated (${e.newlyFingerprinted} checked). '
              'Connection interrupted with ~${e.remainingEmails} left — tap Scan again to finish.';
        }
      } else {
        if (isAiRateLimit) {
          errorMessage = e.cause.toString();
        } else if (isGmailRateLimit) {
          errorMessage =
              'Gmail API temporary rate limit reached. Wait ~30 seconds and tap Scan again.';
        } else {
          errorMessage =
              'Network connection dropped during scan. Please check Wi-Fi/data and tap Scan again.';
        }
      }
      return ScanTriggerResult.failed;
    } catch (e) {
      AppLogger.instance.error(LogCategory.gmail, 'scanEmails failed: $e');
      errorMessage = 'Scan error: ${e.toString().replaceFirst('Exception: ', '')}';
      await syncWithDrive(silent: true);
      return ScanTriggerResult.failed;
    } finally {
      await _setKeepScreenOn(false);
      isScanning = false;
      AppLogger.instance.diag('Scan ENDED (error=${errorMessage != null}, status=${statusMessage ?? '-'})');
      isStoppingScan = false;
      _scanCancelRequested = false;
      scanProgress = null;
      notifyListeners();
    }
  }

  Future<void> addManualJob({
    required String company,
    required String role,
    required JobStatus status,
    required DateTime appliedDate,
    String note = '',
  }) async {
    final now = DateTime.now();
    final cleanNote =
        note.trim().isNotEmpty ? note.trim() : 'Added manually (${status.label})';
    final job = JobApplication(
      id: 'manual_${now.microsecondsSinceEpoch}',
      company: company.trim(),
      role: role.trim().isEmpty ? 'General Role' : role.trim(),
      status: status,
      appliedDate: appliedDate,
      lastUpdated: now,
      latestNote: cleanNote,
      timeline: [
        JobTimelineEvent(
          status: status,
          date: appliedDate,
          note: cleanNote,
        ),
      ],
    );

    final updated = [job, ...data.jobs];
    data = data.copyWith(jobs: updated, updatedAt: now);
    await _settings.saveCloudData(data);
    statusMessage = 'Added ${job.company} (${job.status.label}).';
    notifyListeners();
    await syncWithDrive(silent: true);
  }

  Future<void> updateJobStatus({
    required String jobId,
    required JobStatus newStatus,
    String? note,
  }) async {
    final now = DateTime.now();
    final updatedJobs = data.jobs.map((job) {
      if (job.id != jobId) return job;
      final eventNote = (note != null && note.trim().isNotEmpty)
          ? note.trim()
          : 'Updated status to ${newStatus.label}';
      return job.copyWith(
        status: newStatus,
        lastUpdated: now,
        latestNote: eventNote,
        timeline: [
          ...job.timeline,
          JobTimelineEvent(status: newStatus, date: now, note: eventNote),
        ],
      );
    }).toList();

    updatedJobs.sort((a, b) => b.lastUpdated.compareTo(a.lastUpdated));
    data = data.copyWith(jobs: updatedJobs, updatedAt: now);
    await _settings.saveCloudData(data);
    notifyListeners();
    await syncWithDrive(silent: true);
  }

  /// Marks the current assessment/interview as finished ("Assessment 1
  /// taken"), so Next up shows it as waiting for the result. The next email
  /// for this job makes it active again (e.g. Assessment 2 or an interview).
  Future<void> markStageDone(String jobId) async {
    final now = DateTime.now();
    String? note;
    final updatedJobs = data.jobs.map((job) {
      if (job.id != jobId || job.isWaitingForResult) return job;
      if (job.status != JobStatus.test && job.status != JobStatus.interview) {
        return job;
      }
      final round = job.doneCount(job.status) + 1;
      note = job.status == JobStatus.test
          ? 'Assessment $round taken'
          : 'Interview $round done';
      return job.copyWith(
        timeline: [
          ...job.timeline,
          JobTimelineEvent(
            status: job.status,
            date: now,
            note: note!,
            emailId: 'done:${now.microsecondsSinceEpoch}',
            done: true,
          ),
        ],
      );
    }).toList();
    if (note == null) return;
    data = data.copyWith(jobs: updatedJobs, updatedAt: now);
    await _settings.saveCloudData(data);
    statusMessage = '$note. Waiting for the result.';
    notifyListeners();
    await syncWithDrive(silent: true);
  }

  /// Undoes [markStageDone] for this job's newest finished mark.
  Future<void> undoStageDone(String jobId) async {
    final now = DateTime.now();
    var changed = false;
    final updatedJobs = data.jobs.map((job) {
      if (job.id != jobId) return job;
      final mark = job.waitingSince;
      if (mark == null) return job;
      changed = true;
      return job.copyWith(
        timeline: [
          ...job.timeline,
          JobTimelineEvent(
            status: mark.status,
            date: now,
            note: 'Undid "${mark.note}"',
            emailId: 'undo:${mark.emailId ?? ''}',
          ),
        ],
      );
    }).toList();
    if (!changed) return;
    data = data.copyWith(jobs: updatedJobs, updatedAt: now);
    await _settings.saveCloudData(data);
    notifyListeners();
    await syncWithDrive(silent: true);
  }

  Future<void> updatePersonalNotes({
    required String jobId,
    required String personalNotes,
  }) async {
    final now = DateTime.now();
    final updatedJobs = data.jobs.map((job) {
      if (job.id != jobId) return job;
      return job.copyWith(
        personalNotes: personalNotes.trim(),
        lastUpdated: now,
      );
    }).toList();

    data = data.copyWith(jobs: updatedJobs, updatedAt: now);
    await _settings.saveCloudData(data);
    statusMessage = 'Saved personal notes.';
    notifyListeners();
    await syncWithDrive(silent: true);
  }

  Future<void> updateJobDetails({
    required String jobId,
    required String company,
    required String role,
  }) async {
    final cleanCompany = company.trim();
    if (cleanCompany.isEmpty) return;
    final cleanRole = role.trim().isEmpty ? 'General Role' : role.trim();
    final now = DateTime.now();

    final updatedJobs = data.jobs.map((job) {
      if (job.id != jobId) return job;
      return job.copyWith(
        company: cleanCompany,
        role: cleanRole,
        lastUpdated: now,
      );
    }).toList();

    updatedJobs.sort((a, b) => b.lastUpdated.compareTo(a.lastUpdated));
    data = data.copyWith(jobs: updatedJobs, updatedAt: now);
    await _settings.saveCloudData(data);
    statusMessage = 'Updated $cleanCompany details.';
    notifyListeners();
    await syncWithDrive(silent: true);
  }

  Future<void> mergeJobs({
    required String primaryJobId,
    required String duplicateJobId,
  }) async {
    if (primaryJobId == duplicateJobId) return;
    final primaryIdx = data.jobs.indexWhere((j) => j.id == primaryJobId);
    final dupIdx = data.jobs.indexWhere((j) => j.id == duplicateJobId);
    if (primaryIdx < 0 || dupIdx < 0) return;

    final primary = data.jobs[primaryIdx];
    final duplicate = data.jobs[dupIdx];
    final now = DateTime.now();

    // Combine timeline events and deduplicate by emailId/status+date+note.
    final combinedTimeline = primary.mergeWith(duplicate).timeline;

    // Pick highest status progression (or newer status on ties).
    final winningStatus =
        duplicate.status.progressionRank > primary.status.progressionRank
            ? duplicate.status
            : (primary.status.progressionRank > duplicate.status.progressionRank
                ? primary.status
                : (duplicate.lastUpdated.isAfter(primary.lastUpdated)
                    ? duplicate.status
                    : primary.status));

    final newerSource =
        duplicate.lastUpdated.isAfter(primary.lastUpdated) ? duplicate : primary;

    final promotedRole =
        (primary.role == 'General Role' || primary.role.isEmpty) &&
                duplicate.role.isNotEmpty &&
                duplicate.role != 'General Role'
            ? duplicate.role
            : primary.role;

    final noteParts = <String>[
      if (primary.personalNotes.trim().isNotEmpty) primary.personalNotes.trim(),
      if (duplicate.personalNotes.trim().isNotEmpty &&
          duplicate.personalNotes.trim() != primary.personalNotes.trim())
        duplicate.personalNotes.trim(),
    ];

    final mergedJob = primary.copyWith(
      role: promotedRole,
      status: winningStatus,
      appliedDate: primary.appliedDate.isBefore(duplicate.appliedDate)
          ? primary.appliedDate
          : duplicate.appliedDate,
      lastUpdated: now,
      latestNote: newerSource.latestNote.isNotEmpty
          ? newerSource.latestNote
          : primary.latestNote,
      personalNotes: noteParts.join('\n\n'),
      isPriority: primary.isPriority || duplicate.isPriority,
      companyDomain: primary.companyDomain ?? duplicate.companyDomain,
      nextDeadline: primary.nextDeadline ?? duplicate.nextDeadline,
      nextDeadlineLabel:
          primary.nextDeadlineLabel ?? duplicate.nextDeadlineLabel,
      meetingUrl: primary.meetingUrl ?? duplicate.meetingUrl,
      recruiterName: primary.recruiterName ?? duplicate.recruiterName,
      recruiterEmail: primary.recruiterEmail ?? duplicate.recruiterEmail,
      portalUrl: primary.portalUrl ?? duplicate.portalUrl,
      sourceThreadId: primary.sourceThreadId ?? duplicate.sourceThreadId,
      lastEmailSubject: newerSource.lastEmailSubject ?? primary.lastEmailSubject,
      timeline: combinedTimeline,
    );

    final updatedFingerprints = Map<String, EmailFingerprint>.from(
      data.fingerprints,
    );
    updatedFingerprints.updateAll((_, fp) {
      if (fp.matchedJobId != duplicate.id) return fp;
      return EmailFingerprint(
        messageId: fp.messageId,
        contentHash: fp.contentHash,
        scannedAt: fp.scannedAt,
        outcome: fp.outcome,
        matchedJobId: primary.id,
      );
    });

    final updatedJobs = data.jobs
        .where((j) => j.id != duplicate.id)
        .map((j) => j.id == primary.id ? mergedJob : j)
        .toList()
      ..sort((a, b) => b.lastUpdated.compareTo(a.lastUpdated));

    data = data.copyWith(
      jobs: updatedJobs,
      fingerprints: updatedFingerprints,
      deletedJobIds: {...data.deletedJobIds, duplicate.id},
      updatedAt: now,
    );
    await _settings.saveCloudData(data);
    statusMessage = 'Merged duplicate into ${mergedJob.company}.';
    notifyListeners();
    await syncWithDrive(silent: true);
  }

  Future<void> toggleJobPriority(String jobId) async {
    final now = DateTime.now();
    String? companyName;
    var nextPriority = false;
    final updatedJobs = data.jobs.map((job) {
      if (job.id != jobId) return job;
      nextPriority = !job.isPriority;
      companyName = job.company;
      return job.copyWith(
        isPriority: nextPriority,
        lastUpdated: now,
      );
    }).toList();
    if (companyName == null) return;

    data = data.copyWith(jobs: updatedJobs, updatedAt: now);
    await _settings.saveCloudData(data);
    statusMessage = nextPriority
        ? 'Marked $companyName as Priority.'
        : 'Removed $companyName from Priority.';
    notifyListeners();
    await syncWithDrive(silent: true);
  }

  Future<void> deleteJob(String jobId) async {
    final idx = data.jobs.indexWhere((j) => j.id == jobId);
    if (idx < 0) return;
    final now = DateTime.now();
    final target = data.jobs[idx];
    final updatedJobs = data.jobs.where((j) => j.id != jobId).toList();
    final updatedTrash = [
      target.copyWith(deletedAt: now),
      ...data.trashedJobs.where((j) => j.id != jobId),
    ];
    data = data
        .copyWith(
          jobs: updatedJobs,
          trashedJobs: updatedTrash,
          updatedAt: now,
        )
        .purgeExpiredTrash(nowOverride: now);
    await _settings.saveCloudData(data);
    statusMessage =
        'Moved ${target.company} to Delete Bin (auto-deletes in 30 days).';
    notifyListeners();
    await syncWithDrive(silent: true);
  }

  Future<void> restoreFromTrash(String jobId) async {
    final idx = data.trashedJobs.indexWhere((j) => j.id == jobId);
    if (idx < 0) return;
    final now = DateTime.now();
    final target = data.trashedJobs[idx];
    final restored = target.copyWith(
      clearDeletedAt: true,
      lastUpdated: now,
    );
    final updatedTrash =
        data.trashedJobs.where((j) => j.id != jobId).toList();
    final updatedJobs = [
      restored,
      ...data.jobs.where((j) => j.id != jobId),
    ]..sort((a, b) => b.lastUpdated.compareTo(a.lastUpdated));

    data = data.copyWith(
      jobs: updatedJobs,
      trashedJobs: updatedTrash,
      updatedAt: now,
    );
    await _settings.saveCloudData(data);
    statusMessage = 'Restored ${restored.company} from Delete Bin.';
    notifyListeners();
    await syncWithDrive(silent: true);
  }

  Future<void> permanentlyDeleteFromTrash(String jobId) async {
    final now = DateTime.now();
    final updatedTrash =
        data.trashedJobs.where((j) => j.id != jobId).toList();
    data = data.copyWith(
      trashedJobs: updatedTrash,
      deletedJobIds: {...data.deletedJobIds, jobId},
      updatedAt: now,
    );
    await _settings.saveCloudData(data);
    statusMessage = 'Permanently deleted item from Delete Bin.';
    notifyListeners();
    await syncWithDrive(silent: true);
  }

  Future<void> emptyTrash() async {
    if (data.trashedJobs.isEmpty) return;
    final now = DateTime.now();
    final allTrashedIds = data.trashedJobs.map((j) => j.id).toSet();
    data = data.copyWith(
      trashedJobs: const [],
      deletedJobIds: {...data.deletedJobIds, ...allTrashedIds},
      updatedAt: now,
    );
    await _settings.saveCloudData(data);
    statusMessage = 'Emptied Delete Bin.';
    notifyListeners();
    await syncWithDrive(silent: true);
  }

  void purgeExpiredTrashNow({DateTime? nowOverride}) {
    final purged = data.purgeExpiredTrash(nowOverride: nowOverride);
    if (!identical(purged, data)) {
      data = purged;
      _settings.saveCloudData(data);
      notifyListeners();
    }
  }
}
