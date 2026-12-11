import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/job_application.dart';
import '../../services/app_logger.dart';
import '../../services/job_scanner_service.dart';
import '../../state/trackly_controller.dart';
import '../theme/trackly_theme.dart';
import '../widgets/ai_data_notice.dart';
import '../widgets/company_logo_avatar.dart';
import '../widgets/first_scan_dialog.dart';
import '../widgets/glass_surface.dart';
import '../widgets/job_detail_sheet.dart';
import '../widgets/nocturne_widgets.dart';
import '../widgets/quick_menu.dart';
import '../widgets/scan_overlay.dart';
import 'onboarding_screen.dart';
import 'tab_nav.dart';

enum JobSortOption {
  latestUpdate('Latest Update', 'Latest'),
  priorityFirst('Priority First', 'Priority'),
  activeFirst('Active First', 'Active'),
  dateApplied('Date Applied', 'Applied'),
  companyAZ('Company A–Z', 'A–Z');

  final String label;
  final String shortLabel;

  const JobSortOption(this.label, this.shortLabel);
}

/// Main Trackly dashboard (Design 2 "Nocturne").
///
/// Visual layer only: filtering, sorting, scanning and job actions keep the
/// exact behaviour and controller calls they had before the redesign.
class HomeScreen extends StatefulWidget {
  final TracklyController controller;

  const HomeScreen({super.key, required this.controller});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  JobStatus? _selectedFilter;
  bool _priorityOnly = false;
  JobSortOption _sortOption = JobSortOption.latestUpdate;
  String _searchQuery = '';
  final _searchController = TextEditingController();
  final _nextUpController = PageController(viewportFraction: 0.86);
  int _nextUpPage = 0;

  // Scan visuals.
  bool _scanExpanded = false;
  bool _userScan = false;
  bool _wasScanning = false;
  ScanProgress? _lastProgress;
  (int, int)? _finish;
  String? _finishDetail;
  String? _lastStatus;
  // Decided once at startup; stays on until the user finishes or skips it,
  // even when sign-in restores jobs from Drive midway.
  bool? _onboarding;
  bool _dockUpdatePending = false;
  // Diagnostics: last logged screen state / Next up contents.
  String? _diagState;
  String? _diagNextUp;
  // Jobs whose entrance animation has already played. A row animates in only
  // the first time it appears, so re-sorting during a scan never makes rows
  // fade out and back in (which looked like flicker).
  final Set<String> _enteredJobIds = {};

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    TracklyPrefs.boardView.addListener(_onPrefsChanged);
  }

  void _onPrefsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    TracklyPrefs.boardView.removeListener(_onPrefsChanged);
    _searchController.dispose();
    _nextUpController.dispose();
    super.dispose();
  }

  /// The dock hides while a full-screen flow (onboarding, expanded scan,
  /// "Scan complete") covers the Jobs screen.
  bool get _shouldHideDock {
    final ctrl = widget.controller;
    return (_onboarding == true && !ctrl.isScanning && _finish == null) ||
        (ctrl.isScanning && _scanExpanded) ||
        _finish != null;
  }

  /// Brings the shared dock in line with this screen's current state. During
  /// a build it waits for the end of the frame (a frame is requested so it
  /// never waits for a later one) and re-checks the state at that moment, so
  /// the dock can never be left showing an earlier state.
  void _syncDock() {
    if (!mounted || TracklyPrefs.dockHidden.value == _shouldHideDock) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    final midFrame = phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.transientCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks;
    if (!midFrame) {
      TracklyPrefs.dockHidden.value = _shouldHideDock;
      return;
    }
    if (_dockUpdatePending) return;
    _dockUpdatePending = true;
    AppLogger.instance.diag(
        'Dock change to hidden=$_shouldHideDock deferred to end of frame');
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _dockUpdatePending = false;
      if (mounted && TracklyPrefs.dockHidden.value != _shouldHideDock) {
        TracklyPrefs.dockHidden.value = _shouldHideDock;
      }
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  void _onControllerChanged() {
    final ctrl = widget.controller;
    if (ctrl.scanProgress != null) _lastProgress = ctrl.scanProgress;
    if (_wasScanning && !ctrl.isScanning && mounted) {
      final p = _lastProgress;
      setState(() {
        if (_userScan) {
          _finish = (p?.jobsAdded ?? 0, p?.jobsUpdated ?? 0);
          _finishDetail = ctrl.statusMessage;
        }
        _userScan = false;
        _scanExpanded = false;
      });
    }
    _wasScanning = ctrl.isScanning;
    _syncDock();

    // Status messages no longer sit as a banner on the Jobs screen: after a
    // scan they appear on the "Scan complete" screen, otherwise as a toast.
    final msg = ctrl.statusMessage;
    if (msg != null && msg != _lastStatus && mounted) {
      _lastStatus = msg;
      final shownOnFinish = _finish != null && _finishDetail == msg;
      Future.microtask(() {
        if (!mounted) return;
        if (!shownOnFinish && ModalRoute.of(context)?.isCurrent == true) {
          showNocturneToast(context, msg);
        }
        if (ctrl.statusMessage == msg && ctrl.errorMessage == null) {
          ctrl.clearMessages();
        }
      });
    } else if (msg == null) {
      _lastStatus = null;
    }
  }

  // ---------------------------------------------------------------- actions

  Future<void> _handleScanEmails() async {
    final ctrl = widget.controller;
    if (ctrl.user == null) {
      if (!mounted) return;
      showNocturneToast(context, 'Sign in with Google first to scan Gmail.',
          error: true);
      _openSettings();
      return;
    }

    DateTime? startDate;
    if (ctrl.data.scanStartDate == null) {
      startDate = await showDialog<DateTime>(
        context: context,
        builder: (_) => const FirstScanDialog(),
      );
      if (startDate == null) return;
    }

    if (!mounted) return;
    if (ctrl.needsAiNotice &&
        !await ensureAiDataNotice(context, ctrl, ctrl.selectedProvider)) {
      return;
    }
    if (!mounted) return;

    setState(() {
      _userScan = true;
      _scanExpanded = true;
    });
    await ctrl.scanEmails(firstTimeStartDate: startDate);
  }

  Future<void> _startFromOnboarding(DateTime date) async {
    final ctrl = widget.controller;
    if (ctrl.user == null) {
      showNocturneToast(context, 'Sign in with Google first to scan Gmail.',
          error: true);
      return;
    }
    if (ctrl.needsAiNotice &&
        !await ensureAiDataNotice(context, ctrl, ctrl.selectedProvider)) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _onboarding = false;
      _userScan = true;
      _scanExpanded = true;
    });
    await ctrl.scanEmails(firstTimeStartDate: date);
  }

  void _openSettings() {
    goToTab(context, widget.controller, from: 0, to: 2);
  }

  void _openSettingsDirect() {
    goToTab(context, widget.controller, from: 0, to: 2);
  }

  void _openJobDetails(JobApplication job) {
    showFrostedModalSheet<void>(
      context: context,
      builder: (_) => JobDetailSheet(
        job: job,
        controller: widget.controller,
      ),
    );
  }

  Future<void> _showJobActionPopup(JobApplication job) async {
    final ctrl = widget.controller;
    final liveJob = ctrl.data.jobs.firstWhere(
      (j) => j.id == job.id,
      orElse: () => job,
    );
    final action = await showQuickMenu(
      context,
      job: liveJob,
      canMerge: ctrl.data.jobs.length > 1,
    );
    if (!mounted) return;
    await runQuickAction(
      context,
      ctrl,
      liveJob,
      action,
      onDetails: () => _openJobDetails(liveJob),
    );
  }

  int _activeSortWeight(JobStatus status) {
    switch (status) {
      case JobStatus.offer:
        return 0;
      case JobStatus.interview:
        return 1;
      case JobStatus.test:
        return 2;
      case JobStatus.applied:
        return 3;
      case JobStatus.rejected:
        return 4;
    }
  }

  void _sortJobs(List<JobApplication> jobs) {
    jobs.sort((a, b) {
      switch (_sortOption) {
        case JobSortOption.latestUpdate:
          return b.lastUpdated.compareTo(a.lastUpdated);
        case JobSortOption.priorityFirst:
          if (a.isPriority != b.isPriority) return a.isPriority ? -1 : 1;
          return b.lastUpdated.compareTo(a.lastUpdated);
        case JobSortOption.dateApplied:
          final cmp = b.appliedDate.compareTo(a.appliedDate);
          return cmp != 0 ? cmp : b.lastUpdated.compareTo(a.lastUpdated);
        case JobSortOption.companyAZ:
          final cmp = a.company.toLowerCase().compareTo(b.company.toLowerCase());
          return cmp != 0 ? cmp : b.lastUpdated.compareTo(a.lastUpdated);
        case JobSortOption.activeFirst:
          final cmp =
              _activeSortWeight(a.status).compareTo(_activeSortWeight(b.status));
          return cmp != 0 ? cmp : b.lastUpdated.compareTo(a.lastUpdated);
      }
    });
  }

  static const _sortMeta = <JobSortOption, (IconData, String)>{
    JobSortOption.latestUpdate: (Icons.update_rounded, 'Most recent activity first'),
    JobSortOption.priorityFirst: (Icons.star_outline_rounded, 'Starred jobs on top'),
    JobSortOption.activeFirst: (Icons.bolt_rounded, 'Offers, interviews and tests first'),
    JobSortOption.dateApplied: (Icons.event_rounded, 'Newest applications first'),
    JobSortOption.companyAZ: (Icons.sort_by_alpha_rounded, 'Alphabetical by company'),
  };

  Future<void> _openSortSheet() async {
    final chosen = await showFrostedModalSheet<JobSortOption>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: TracklyColors.line2,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const NocturneHeading('Sort by'),
              const SizedBox(height: 12),
              for (final opt in JobSortOption.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: NocturneTappable(
                    onTap: () => Navigator.of(ctx).pop(opt),
                    selected: opt == _sortOption,
                    semanticLabel: opt.label,
                    pressedScale: 0.98,
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: opt == _sortOption
                            ? TracklyColors.surface2
                            : TracklyColors.surface1,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: opt == _sortOption
                              ? const Color(0x99FFFFFF)
                              : TracklyColors.line,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(_sortMeta[opt]!.$1,
                              size: 20,
                              color: opt == _sortOption
                                  ? TracklyColors.text
                                  : TracklyColors.text2),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  opt.label,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    color: TracklyColors.text,
                                  ),
                                ),
                                Text(
                                  _sortMeta[opt]!.$2,
                                  style: const TextStyle(
                                      fontSize: 12, color: TracklyColors.text3),
                                ),
                              ],
                            ),
                          ),
                          if (opt == _sortOption)
                            const Icon(Icons.check_rounded,
                                size: 20, color: Colors.white),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (chosen != null && mounted) setState(() => _sortOption = chosen);
  }

  void _setStatusFilter(JobStatus status) {
    setState(() {
      _priorityOnly = false;
      _selectedFilter = _selectedFilter == status ? null : status;
    });
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _priorityOnly = false;
      _selectedFilter = null;
      _searchQuery = '';
    });
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final allJobs = ctrl.data.jobs;

        if (ctrl.isInitialized && _onboarding == null) {
          _onboarding = ctrl.user == null &&
              allJobs.isEmpty &&
              ctrl.data.scanStartDate == null;
        }
        _syncDock();
        final diagState = 'initialized=${ctrl.isInitialized} '
            'signedIn=${ctrl.user != null} jobs=${allJobs.length} '
            'onboarding=$_onboarding scanning=${ctrl.isScanning} '
            'scanExpanded=$_scanExpanded finishScreen=${_finish != null} '
            'dockShouldHide=$_shouldHideDock dockHidden=${TracklyPrefs.dockHidden.value}';
        if (diagState != _diagState) {
          _diagState = diagState;
          AppLogger.instance.diag('Jobs screen state: $diagState');
        }
        if (_onboarding == true && !ctrl.isScanning && _finish == null) {
          return OnboardingScreen(
            controller: ctrl,
            onStartScan: _startFromOnboarding,
            onSkip: () => setState(() => _onboarding = false),
            onOpenSettings: _openSettingsDirect,
          );
        }

        final filteredJobs = allJobs.where((job) {
          if (_priorityOnly && !job.isPriority) {
            return false;
          }
          if (!_priorityOnly &&
              _selectedFilter != null &&
              job.status != _selectedFilter) {
            return false;
          }
          if (_searchQuery.trim().isNotEmpty) {
            final q = _searchQuery.trim().toLowerCase();
            return job.company.toLowerCase().contains(q) ||
                job.role.toLowerCase().contains(q) ||
                job.latestNote.toLowerCase().contains(q);
          }
          return true;
        }).toList();
        _sortJobs(filteredJobs);

        final p = ctrl.scanProgress ?? _lastProgress;
        final visual = ScanVisual(
          checked: p?.totalListed ?? 0,
          skipped: p?.skippedFingerprinted ?? 0,
          ignored: p?.ignoredNonJob ?? 0,
          aiRead: p?.analyzedWithAi ?? 0,
          added: p?.jobsAdded ?? 0,
          updated: p?.jobsUpdated ?? 0,
          message: p?.message ?? 'Starting scan...',
          providerName: ctrl.selectedProvider.displayName,
        );

        return Stack(
          children: [
            TracklyBackdrop(
              child: Scaffold(
                backgroundColor: Colors.black,
                extendBody: true,
                body: SafeArea(
                  bottom: false,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 920),
                      child: Column(
                        children: [
                          _buildHeader(ctrl),
                          AnimatedSize(
                            duration: TracklyMotion.d(
                                context, TracklyTheme.standardDuration),
                            curve: TracklyTheme.smoothCurve,
                            child: Column(
                              children: [
                                if (ctrl.errorMessage != null)
                                  _buildAlertBanner(
                                    message: ctrl.errorMessage!,
                                    isError: true,
                                    onDismiss: ctrl.clearMessages,
                                  ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: !ctrl.isInitialized
                                ? _buildLoading()
                                : allJobs.isEmpty
                                    ? _buildEmptyState(ctrl)
                                    : _buildBody(allJobs, filteredJobs),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (ctrl.isScanning && !_scanExpanded)
              Positioned(
                top: MediaQuery.paddingOf(context).top + 64,
                left: 0,
                right: 0,
                child: Center(
                  child: ScanMiniPill(
                    percent: visual.percent,
                    stopping: ctrl.isStoppingScan,
                    onExpand: () => setState(() => _scanExpanded = true),
                    onStop: ctrl.stopScan,
                  ),
                ),
              ),
            if (ctrl.isScanning && _scanExpanded)
              Positioned.fill(
                child: ScanRadarScreen(
                  v: visual,
                  stopping: ctrl.isStoppingScan,
                  onStop: ctrl.stopScan,
                  onMinimise: () => setState(() => _scanExpanded = false),
                ),
              ),
            if (_finish != null)
              Positioned.fill(
                child: ScanFinishScreen(
                  added: _finish!.$1,
                  updated: _finish!.$2,
                  detail: _finishDetail,
                  onDone: () {
                    setState(() {
                      _finish = null;
                      _finishDetail = null;
                    });
                    _syncDock();
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildBody(
    List<JobApplication> allJobs,
    List<JobApplication> filteredJobs,
  ) {
    // Next up follows the status chips (e.g. "Test" shows only tests); it is
    // hidden only while searching.
    final upcoming = _upcoming(allJobs).where((j) {
      if (_priorityOnly) return j.isPriority;
      if (_selectedFilter != null) return j.status == _selectedFilter;
      return true;
    }).toList();
    final diagNextUp = () {
      final actionable = allJobs
          .where((j) =>
              j.status == JobStatus.test || j.status == JobStatus.interview)
          .map((j) =>
              '${j.company}[${j.status.name}, deadline=${j.nextDeadline?.toIso8601String() ?? 'none'}, '
              'updated=${j.lastUpdated.toIso8601String()}]')
          .join('; ');
      return 'shown=${upcoming.length} '
          'visible=${upcoming.isNotEmpty && _searchQuery.trim().isEmpty} '
          'filter=${_priorityOnly ? 'priority' : _selectedFilter?.name ?? 'all'} '
          'searching=${_searchQuery.trim().isNotEmpty} '
          'items=[${upcoming.map((j) => j.company).join(', ')}] '
          'tests/interviews in data: $actionable';
    }();
    if (diagNextUp != _diagNextUp) {
      _diagNextUp = diagNextUp;
      AppLogger.instance.diag('Next up: $diagNextUp');
    }
    final header = <Widget>[
      _buildPipeline(allJobs),
      if (upcoming.isNotEmpty && _searchQuery.trim().isEmpty)
        _buildNextUp(upcoming),
      _buildSearchAndFilters(allJobs),
    ];

    if (TracklyPrefs.boardView.value && filteredJobs.isNotEmpty) {
      return CustomScrollView(
        slivers: [
          SliverList(delegate: SliverChildListDelegate(header)),
          SliverFillRemaining(
            hasScrollBody: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 420),
              child: _buildBoard(filteredJobs),
            ),
          ),
        ],
      );
    }

    final items = <Widget>[...header];
    if (filteredJobs.isEmpty) {
      items.add(SizedBox(
        height: 380,
        child: NocturneEmptyState(
          icon: Icons.filter_list_off_rounded,
          title: 'No matches',
          body: _priorityOnly
              ? 'No priority jobs yet. Long-press any job to mark it Priority.'
              : 'No jobs match your current filter or search.',
          action: NocturneButton.glass(
            label: 'Clear filters',
            onPressed: _clearFilters,
          ),
        ),
      ));
    } else {
      final grouped = _sortOption == JobSortOption.latestUpdate;
      String? lastDay;
      for (var i = 0; i < filteredJobs.length; i++) {
        final job = filteredJobs[i];
        if (grouped) {
          final day = _dayLabel(job.lastUpdated);
          if (day != lastDay) {
            lastDay = day;
            items.add(Padding(
              padding: EdgeInsets.fromLTRB(24, i == 0 ? 4 : 14, 20, 10),
              child: NocturneOverline(day),
            ));
          }
        }
        items.add(Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: _buildJobRow(job, i),
        ));
      }
      items.add(const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Center(
          child: Text(
            'Long-press any card for the quick menu',
            style: TextStyle(fontSize: 12, color: TracklyColors.text3),
          ),
        ),
      ));
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 144),
      children: items,
    );
  }

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('EEE, MMM d').format(d);
  }

  // ----------------------------------------------------------------- header

  Widget _buildHeader(TracklyController ctrl) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
      decoration: const BoxDecoration(
        color: Colors.black,
        border: Border(bottom: BorderSide(color: TracklyColors.line)),
      ),
      child: Row(
        children: [
          const TracklyLogoMark(size: 38),
          const Spacer(),
          if (ctrl.isScanning)
            NocturneIconButton(
              icon: Icons.refresh_rounded,
              tooltip: 'Open scan progress',
              color: TracklyColors.success,
              spinning: true,
              onPressed: () => setState(() => _scanExpanded = true),
            )
          else
            NocturneIconButton(
              icon: Icons.radar_rounded,
              tooltip: 'Scan emails',
              onPressed: _handleScanEmails,
            ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- pipeline

  Widget _buildPipeline(List<JobApplication> allJobs) {
    final total = allJobs.length;
    int countFor(JobStatus s) => allJobs.where((j) => j.status == s).length;
    final inPlay = total - countFor(JobStatus.rejected);
    final responded = total - countFor(JobStatus.applied);
    final response = total == 0 ? 0 : ((responded * 100) / total).round();
    final priority = allJobs.where((j) => j.isPriority).length;

    final shownCount = _priorityOnly
        ? priority
        : (_selectedFilter != null ? countFor(_selectedFilter!) : total);
    final label = _priorityOnly
        ? 'Priority'
        : (_selectedFilter?.label ?? 'Applications');

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              CountUpText(
                shownCount,
                id: 'home_total',
                style: const TextStyle(
                  fontFamily: TracklyTheme.fontDisplay,
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  color: TracklyColors.text,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                label.toUpperCase(),
                style: const TextStyle(
                  fontSize: 12,
                  letterSpacing: 1.4,
                  color: TracklyColors.text3,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$inPlay in play · $response% response · $priority priority',
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: kMono.copyWith(color: TracklyColors.text2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildStatusBar(allJobs),
        ],
      ),
    );
  }

  Widget _buildStatusBar(List<JobApplication> allJobs) {
    final present = JobStatus.values
        .where((s) => allJobs.any((j) => j.status == s))
        .toList();
    if (present.isEmpty) return const SizedBox(height: 12);
    return LayoutBuilder(
      builder: (context, c) {
        const gap = 4.0;
        final avail =
            math.max(0.0, c.maxWidth - gap * (present.length - 1));
        final total = allJobs.length;
        final raw = [
          for (final s in present)
            math.max(10.0,
                avail * allJobs.where((j) => j.status == s).length / total),
        ];
        final sum = raw.fold<double>(0, (a, b) => a + b);
        final widths = [
          for (final w in raw) sum <= 0 ? 0.0 : math.max(0.0, w * avail / sum),
        ];
        return SizedBox(
          height: 28,
          child: Row(
            children: [
              for (var i = 0; i < present.length; i++) ...[
                if (i > 0) const SizedBox(width: gap),
                _segment(present[i], widths[i],
                    allJobs.where((j) => j.status == present[i]).length),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _segment(JobStatus s, double width, int count) {
    final active = !_priorityOnly && _selectedFilter == s;
    final dim = (_selectedFilter != null || _priorityOnly) && !active;
    return Semantics(
      button: true,
      selected: active,
      label: '${s.label}, $count ${count == 1 ? 'job' : 'jobs'}. Filter',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _setStatusFilter(s),
        child: SizedBox(
          width: width,
          child: Center(
            child: AnimatedContainer(
              duration: TracklyMotion.d(context, TracklyTheme.standardDuration),
              curve: TracklyTheme.springCurve,
              height: active ? 12 : 8,
              decoration: BoxDecoration(
                color: statusColor(s).withValues(alpha: dim ? 0.28 : 1),
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------------------- next up

  /// Everything that needs action: jobs with a future deadline (soonest
  /// first), then recent tests and interviews whose email gave no date.
  List<JobApplication> _upcoming(List<JobApplication> jobs) {
    final now = DateTime.now();
    final cutoff = now.subtract(const Duration(hours: 1));
    final recent = now.subtract(const Duration(days: 21));
    final dated = <JobApplication>[];
    final undated = <JobApplication>[];
    for (final j in jobs) {
      if (j.status == JobStatus.rejected) continue;
      final d = j.nextDeadline;
      if (d != null && d.isAfter(cutoff)) {
        dated.add(j);
      } else if ((j.status == JobStatus.test ||
              j.status == JobStatus.interview) &&
          j.lastUpdated.isAfter(recent)) {
        undated.add(j);
      }
    }
    dated.sort((a, b) => a.nextDeadline!.compareTo(b.nextDeadline!));
    undated.sort((a, b) => b.lastUpdated.compareTo(a.lastUpdated));
    return [...dated, ...undated];
  }

  Widget _buildNextUp(List<JobApplication> upcoming) {
    final page = _nextUpPage.clamp(0, upcoming.length - 1);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                const NocturneOverline('Next up'),
                const Spacer(),
                Text('${page + 1} of ${upcoming.length}', style: kMono),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (upcoming.length == 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _buildNextUpCard(upcoming.first),
            )
          else
            SizedBox(
              height: 86,
              child: PageView.builder(
                controller: _nextUpController,
                padEnds: false,
                itemCount: upcoming.length,
                onPageChanged: (p) => setState(() => _nextUpPage = p),
                itemBuilder: (_, i) => Padding(
                  padding: EdgeInsets.only(left: i == 0 ? 20 : 6, right: 6),
                  child: _buildNextUpCard(upcoming[i]),
                ),
              ),
            ),
          if (upcoming.length > 1) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < upcoming.length; i++)
                  AnimatedContainer(
                    duration:
                        TracklyMotion.d(context, TracklyTheme.standardDuration),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == page ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == page ? Colors.white : TracklyColors.line2,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNextUpCard(JobApplication job) {
    final d = job.nextDeadline;
    final when = d != null && d.isAfter(DateTime.now()) ? d : null;
    final label = (job.nextDeadlineLabel ?? '').trim();
    final fallbackLabel = job.status == JobStatus.test
        ? 'Assessment'
        : job.status == JobStatus.interview
            ? 'Interview'
            : job.status.label;
    final color = statusColor(job.status);
    return GlassSurface(
      borderRadius: 20,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      onTap: () => _openJobDetails(job),
      child: Row(
        children: [
          CompanyLogoAvatar(
            company: job.company,
            domain: job.companyDomain,
            accentColor: color,
            size: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label.isEmpty ? fallbackLabel : label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
                Text(
                  job.company,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: TracklyTheme.fontDisplay,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: TracklyColors.text,
                  ),
                ),
                Text(
                  when != null
                      ? DateFormat('EEE, MMM d · h:mm a').format(when)
                      : 'No date in the email',
                  maxLines: 1,
                  style: kMono.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (when != null) ...[
                Semantics(
                  label: countdownSemantics(when),
                  excludeSemantics: true,
                  child: Text(
                    formatCountdown(when),
                    style: kMono.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: TracklyColors.text,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
              ],
              NocturneButton(
                label: 'Open',
                height: 32,
                onPressed: () => _openJobDetails(job),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------- banners

  Widget _buildAlertBanner({
    required String message,
    required bool isError,
    required VoidCallback onDismiss,
  }) {
    final fg = isError ? TracklyColors.rejected : TracklyColors.success;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: GlassSurface(
        borderRadius: 18,
        borderColor: fg.withValues(alpha: 0.35),
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        child: Row(
          children: [
            Icon(
              isError ? Icons.error_outline_rounded : Icons.check_circle_outline,
              color: fg,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: fg, fontWeight: FontWeight.w500),
              ),
            ),
            IconButton(
              tooltip: 'Dismiss',
              icon: Icon(Icons.close_rounded, size: 18, color: fg),
              onPressed: onDismiss,
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------- search & filters

  Widget _buildSearchAndFilters(List<JobApplication> allJobs) {
    int countFor(JobStatus status) =>
        allJobs.where((j) => j.status == status).length;
    final priorityCount = allJobs.where((j) => j.isPriority).length;
    final pill = OutlineInputBorder(
      borderRadius: BorderRadius.circular(TracklyTheme.pillRadius),
      borderSide: const BorderSide(color: TracklyColors.line),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _searchQuery = v),
                    decoration: InputDecoration(
                      hintText: 'Search company, role or note',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      fillColor: TracklyColors.surface1,
                      border: pill,
                      enabledBorder: pill,
                      focusedBorder: pill.copyWith(
                        borderSide: const BorderSide(color: Color(0xB3FFFFFF)),
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? SizedBox(
                              width: 44,
                              height: 44,
                              child: IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              ),
                            )
                          : null,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                NocturneIconButton(
                  icon: Icons.swap_vert_rounded,
                  tooltip: 'Sort jobs (${_sortOption.label})',
                  showDot: _sortOption != JobSortOption.latestUpdate,
                  onPressed: _openSortSheet,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                NocturnePill(
                  label: 'All',
                  count: allJobs.length,
                  selected: !_priorityOnly && _selectedFilter == null,
                  onTap: () => setState(() {
                    _priorityOnly = false;
                    _selectedFilter = null;
                  }),
                ),
                const SizedBox(width: 8),
                NocturnePill(
                  label: 'Priority',
                  count: priorityCount,
                  color: TracklyColors.test,
                  selected: _priorityOnly,
                  onTap: () => setState(() {
                    _priorityOnly = !_priorityOnly;
                    if (_priorityOnly) _selectedFilter = null;
                  }),
                ),
                for (final status in JobStatus.values) ...[
                  const SizedBox(width: 8),
                  NocturnePill(
                    label: status.label,
                    count: countFor(status),
                    color: statusColor(status),
                    selected: !_priorityOnly && _selectedFilter == status,
                    onTap: () => _setStatusFilter(status),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------- rows

  Widget _buildJobRow(JobApplication job, int index) {
    final dateText = DateFormat('MMM d').format(job.lastUpdated);
    final accent = statusColor(job.status);
    final isNew = DateTime.now().difference(job.appliedDate).inHours < 24;

    final row = Opacity(
        opacity: job.status == JobStatus.rejected ? 0.7 : 1,
        child: _HoverSpotlight(
          child: GlassSurface(
            borderRadius: TracklyTheme.cardRadius,
            onTap: () => _openJobDetails(job),
            onLongPress: () => _showJobActionPopup(job),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                CompanyLogoAvatar(
                  company: job.company,
                  domain: job.companyDomain,
                  accentColor: accent,
                  size: 46,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              job.company,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: TracklyTheme.fontDisplay,
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.2,
                                color: TracklyColors.text,
                              ),
                            ),
                          ),
                          if (job.isPriority) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.star_rounded,
                                size: 14, color: TracklyColors.test),
                          ],
                          if (isNew) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'NEW',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.black,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        job.role,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13.5, color: TracklyColors.text2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StatusTag(job.status),
                    const SizedBox(height: 6),
                    Text(dateText, style: kMono),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    final firstAppearance = _enteredJobIds.add(job.id);
    return GlassEntrance(
      key: ValueKey('job_${job.id}'),
      index: index,
      animate: firstAppearance &&
          index < 8 &&
          !widget.controller.isScanning &&
          !TracklyMotion.off(context),
      child: row,
    );
  }

  // ------------------------------------------------------------------- board

  Widget _buildBoard(List<JobApplication> jobs) {
    return LayoutBuilder(
      builder: (context, c) {
        final fraction = math.min(1.0, 256 / c.maxWidth);
        return PageView(
          controller: PageController(viewportFraction: fraction),
          padEnds: true,
          children: [
            for (final status in JobStatus.values)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 144),
                child: _buildBoardColumn(
                  status,
                  jobs.where((j) => j.status == status).toList(),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildBoardColumn(JobStatus status, List<JobApplication> jobs) {
    final color = statusColor(status);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text(
                status.label,
                style: const TextStyle(
                  fontFamily: TracklyTheme.fontDisplay,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: TracklyColors.text,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: TracklyColors.tint(color, 0.15),
                  borderRadius: BorderRadius.circular(TracklyTheme.pillRadius),
                ),
                child: Text('${jobs.length}',
                    style: kMono.copyWith(color: color)),
              ),
            ],
          ),
        ),
        Expanded(
          child: DashedBorder(
            radius: TracklyTheme.tileRadius,
            color: TracklyColors.line,
            child: Container(
              decoration: BoxDecoration(
                color: TracklyColors.boardColumn,
                borderRadius: BorderRadius.circular(TracklyTheme.tileRadius),
              ),
              padding: const EdgeInsets.all(8),
              child: jobs.isEmpty
                  ? const Center(
                      child: Text(
                        'Nothing here yet',
                        style: TextStyle(fontSize: 13, color: TracklyColors.text3),
                      ),
                    )
                  : ListView.separated(
                      itemCount: jobs.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final job = jobs[i];
                        return GlassSurface(
                          borderRadius: TracklyTheme.cardRadius,
                          borderColor: color.withValues(alpha: 0.3),
                          padding: const EdgeInsets.all(12),
                          onTap: () => _openJobDetails(job),
                          onLongPress: () => _showJobActionPopup(job),
                          child: Row(
                            children: [
                              CompanyLogoAvatar(
                                company: job.company,
                                domain: job.companyDomain,
                                accentColor: color,
                                size: 30,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      job.company,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: TracklyColors.text,
                                      ),
                                    ),
                                    Text(
                                      job.role,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: TracklyColors.text2,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (job.isPriority)
                                const Icon(Icons.star_rounded,
                                    size: 14, color: TracklyColors.test),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------ loading & empty

  Widget _buildLoading() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 144),
      physics: const NeverScrollableScrollPhysics(),
      children: [
        const Row(
          children: [
            SkeletonBox(width: 56, height: 30),
            SizedBox(width: 10),
            SkeletonBox(width: 110, height: 14),
          ],
        ),
        const SizedBox(height: 14),
        const SkeletonBox(height: 8, radius: 4),
        const SizedBox(height: 24),
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: TracklyColors.surface1,
                borderRadius: BorderRadius.circular(TracklyTheme.cardRadius),
                border: Border.all(color: TracklyColors.line),
              ),
              child: const Row(
                children: [
                  SkeletonBox(width: 46, height: 46, radius: 14),
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBox(width: 140, height: 14),
                        SizedBox(height: 8),
                        SkeletonBox(width: 90, height: 12),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildEmptyState(TracklyController ctrl) {
    final Widget action;
    if (ctrl.user == null) {
      action = NocturneButton(
        label: ctrl.hasAppOAuthConfigured ? 'Sign in with Google' : 'Connect Google',
        icon: Icons.login_rounded,
        loading: ctrl.isSigningIn,
        onPressed: ctrl.isSigningIn
            ? null
            : (ctrl.hasAppOAuthConfigured
                ? ctrl.signInWithGoogle
                : _openSettingsDirect),
      );
    } else {
      action = NocturneButton(
        label: 'Scan my emails',
        icon: Icons.radar_rounded,
        onPressed: ctrl.isScanning ? null : _handleScanEmails,
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: 40, bottom: 144),
      child: NocturneEmptyState(
        icon: Icons.mark_email_unread_outlined,
        title: 'No applications yet',
        body: 'Trackly finds jobs you applied to in Gmail and keeps their '
            'status up to date, synced through Google Drive.',
        action: action,
      ),
    );
  }
}

/// Soft white radial spotlight that follows the pointer on hover (desktop).
class _HoverSpotlight extends StatefulWidget {
  final Widget child;

  const _HoverSpotlight({required this.child});

  @override
  State<_HoverSpotlight> createState() => _HoverSpotlightState();
}

class _HoverSpotlightState extends State<_HoverSpotlight> {
  Offset? _pos;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onHover: (e) => setState(() => _pos = e.localPosition),
      onExit: (_) => setState(() => _pos = null),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(TracklyTheme.cardRadius),
        child: CustomPaint(
          foregroundPainter: _SpotPainter(_pos),
          child: widget.child,
        ),
      ),
    );
  }
}

class _SpotPainter extends CustomPainter {
  final Offset? pos;

  const _SpotPainter(this.pos);

  @override
  void paint(Canvas canvas, Size size) {
    if (pos == null) return;
    final shader = RadialGradient(
      colors: const [Color(0x1FFFFFFF), Color(0x00FFFFFF)],
    ).createShader(Rect.fromCircle(center: pos!, radius: 220));
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _SpotPainter old) => old.pos != pos;
}
