import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/job_application.dart';
import '../../state/trackly_controller.dart';
import '../theme/trackly_theme.dart';
import '../widgets/company_logo_avatar.dart';
import '../widgets/first_scan_dialog.dart';
import '../widgets/glass_surface.dart';
import '../widgets/job_detail_sheet.dart';
import '../widgets/nocturne_widgets.dart';
import '../widgets/status_pill.dart';
import 'insights_screen.dart';
import 'settings_screen.dart';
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
/// Visual layer only: all filtering, sorting, scanning and job actions keep
/// the exact behaviour they had before the redesign.
class HomeScreen extends StatefulWidget {
  final TracklyController controller;

  const HomeScreen({super.key, required this.controller});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  JobStatus? _selectedFilter;
  bool _priorityOnly = false;
  bool _boardView = false;
  JobSortOption _sortOption = JobSortOption.latestUpdate;
  String _searchQuery = '';
  final _searchController = TextEditingController();
  final _nextUpController = PageController(viewportFraction: 0.86);
  int _nextUpPage = 0;

  @override
  void dispose() {
    _searchController.dispose();
    _nextUpController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- actions

  Future<void> _handleScanEmails() async {
    final ctrl = widget.controller;
    if (ctrl.user == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sign in with Google first to scan Gmail.'),
        ),
      );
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

    await ctrl.scanEmails(firstTimeStartDate: startDate);
  }

  void _openSettings() {
    Navigator.of(context).push(
      TracklyPageRoute(
        builder: (_) => SettingsScreen(controller: widget.controller),
      ),
    );
  }

  void _openInsights() {
    Navigator.of(context).push(
      TracklyPageRoute(
        builder: (_) => InsightsScreen(controller: widget.controller),
      ),
    );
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
    final hasOtherJobs = ctrl.data.jobs.length > 1;

    final action = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close menu',
      barrierColor: TracklyColors.scrimMenu,
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : TracklyTheme.standardDuration,
      pageBuilder: (ctx, _, _) => _QuickMenu(
        job: liveJob,
        canMerge: hasOtherJobs,
      ),
      transitionBuilder: (ctx, anim, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: TracklyTheme.smoothCurve),
        child: child,
      ),
    );

    if (action == null || !mounted) return;
    switch (action) {
      case 'priority':
        await ctrl.toggleJobPriority(liveJob.id);
        break;
      case 'edit':
        final edited = await showEditJobDetailsDialog(context, liveJob);
        if (edited != null && mounted) {
          await ctrl.updateJobDetails(
            jobId: liveJob.id,
            company: edited.company,
            role: edited.role,
          );
        }
        break;
      case 'merge':
        final duplicate = await showMergeDuplicateDialog(
          context,
          primaryJob: liveJob,
          allJobs: ctrl.data.jobs,
        );
        if (duplicate != null && mounted) {
          await ctrl.mergeJobs(
            primaryJobId: liveJob.id,
            duplicateJobId: duplicate.id,
          );
        }
        break;
      case 'details':
        _openJobDetails(liveJob);
        break;
      case 'delete':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Move to Delete Bin?'),
            content: Text(
              'Move ${liveJob.company} (${liveJob.role}) to Delete Bin? '
              'You can recover it within 30 days before it auto-deletes.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Move to Bin'),
              ),
            ],
          ),
        );
        if (confirmed == true) {
          await ctrl.deleteJob(liveJob.id);
        }
        break;
    }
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

  Color _statusColor(JobStatus s) {
    switch (s) {
      case JobStatus.applied:
        return TracklyColors.applied;
      case JobStatus.test:
        return TracklyColors.test;
      case JobStatus.interview:
        return TracklyColors.interview;
      case JobStatus.offer:
        return TracklyColors.offer;
      case JobStatus.rejected:
        return TracklyColors.rejected;
    }
  }

  void _setStatusFilter(JobStatus? status) {
    setState(() {
      _priorityOnly = false;
      _selectedFilter = _selectedFilter == status ? null : status;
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

        final disableAnimations = MediaQuery.disableAnimationsOf(context);

        return TracklyBackdrop(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            bottomNavigationBar: NocturneDock(
              current: 0,
              onSelect: (i) => goToTab(context, widget.controller, from: 0, to: i),
            ),
            body: SafeArea(
              bottom: false,
              child: !ctrl.isInitialized
                  ? const Center(child: CircularProgressIndicator())
                  : Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 920),
                        child: Column(
                          children: [
                            _buildHeader(ctrl),
                            AnimatedSize(
                              duration: disableAnimations
                                  ? Duration.zero
                                  : TracklyTheme.standardDuration,
                              curve: TracklyTheme.smoothCurve,
                              child: Column(
                                children: [
                                  if (ctrl.isScanning &&
                                      ctrl.scanProgress != null)
                                    _buildScanProgressBanner(ctrl),
                                  if (ctrl.errorMessage != null)
                                    _buildAlertBanner(
                                      message: ctrl.errorMessage!,
                                      isError: true,
                                      onDismiss: ctrl.clearMessages,
                                    ),
                                  if (ctrl.statusMessage != null)
                                    _buildAlertBanner(
                                      message: ctrl.statusMessage!,
                                      isError: false,
                                      onDismiss: ctrl.clearMessages,
                                    ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: allJobs.isEmpty
                                  ? _buildEmptyState(ctrl, false)
                                  : _buildBody(allJobs, filteredJobs, ctrl),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(
    List<JobApplication> allJobs,
    List<JobApplication> filteredJobs,
    TracklyController ctrl,
  ) {
    final upcoming = _upcoming(allJobs);
    final header = <Widget>[
      _buildPipeline(allJobs),
      if (upcoming.isNotEmpty) _buildNextUp(upcoming),
      _buildSearchAndFilters(allJobs),
    ];

    if (_boardView && filteredJobs.isNotEmpty) {
      return Column(
        children: [
          ...header,
          Expanded(child: _buildBoard(filteredJobs)),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 32),
      itemCount: header.length +
          (filteredJobs.isEmpty ? 1 : filteredJobs.length),
      itemBuilder: (_, i) {
        if (i < header.length) return header[i];
        if (filteredJobs.isEmpty) {
          return SizedBox(
            height: 320,
            child: _buildEmptyState(ctrl, allJobs.isNotEmpty),
          );
        }
        final index = i - header.length;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: _buildJobCard(filteredJobs[index], index),
        );
      },
    );
  }

  // ----------------------------------------------------------------- header

  Widget _buildHeader(TracklyController ctrl) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
      child: Row(
        children: [
          const TracklyLogoMark(size: 38),
          const Spacer(),
          NocturneIconButton(
            icon: _boardView
                ? Icons.view_agenda_outlined
                : Icons.view_column_outlined,
            tooltip: _boardView ? 'Show list' : 'Show board',
            onPressed: () => setState(() => _boardView = !_boardView),
          ),
          const SizedBox(width: 10),
          if (ctrl.isScanning)
            NocturneIconButton(
              icon: Icons.stop_rounded,
              tooltip: ctrl.isStoppingScan ? 'Stopping scan' : 'Stop scan',
              color: TracklyColors.rejected,
              borderColor: TracklyColors.rejected.withValues(alpha: 0.5),
              loading: ctrl.isStoppingScan,
              onPressed: ctrl.isStoppingScan ? null : ctrl.stopScan,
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
    const mono = TextStyle(
      fontFamily: TracklyTheme.fontMono,
      fontSize: 12,
      color: TracklyColors.text3,
      fontFeatures: [FontFeature.tabularFigures()],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$total',
                style: const TextStyle(
                  fontFamily: TracklyTheme.fontDisplay,
                  fontSize: 44,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  letterSpacing: -1.5,
                  color: TracklyColors.text,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'applications',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: TracklyColors.text2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text('$inPlay in play · $response% response · $priority priority',
              style: mono),
          const SizedBox(height: 14),
          _buildStatusBar(allJobs),
        ],
      ),
    );
  }

  Widget _buildStatusBar(List<JobApplication> allJobs) {
    final present = JobStatus.values
        .where((s) => allJobs.any((j) => j.status == s))
        .toList();
    if (present.isEmpty) return const SizedBox(height: 8);
    return SizedBox(
      height: 28,
      child: Row(
        children: [
          for (var i = 0; i < present.length; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(
              flex: allJobs.where((j) => j.status == present[i]).length,
              child: Semantics(
                button: true,
                label: 'Filter ${present[i].label}',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _setStatusFilter(present[i]),
                  child: Align(
                    alignment: Alignment.center,
                    child: AnimatedContainer(
                      duration: TracklyTheme.standardDuration,
                      curve: TracklyTheme.smoothCurve,
                      height: 6,
                      decoration: BoxDecoration(
                        color: _statusColor(present[i]).withValues(
                          alpha: (_selectedFilter == null ||
                                  _selectedFilter == present[i])
                              ? 1
                              : 0.25,
                        ),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // --------------------------------------------------------------- next up

  List<JobApplication> _upcoming(List<JobApplication> jobs) {
    final now = DateTime.now().subtract(const Duration(hours: 1));
    final list = jobs
        .where((j) =>
            j.nextDeadline != null &&
            j.nextDeadline!.isAfter(now) &&
            j.status != JobStatus.rejected)
        .toList()
      ..sort((a, b) => a.nextDeadline!.compareTo(b.nextDeadline!));
    return list.take(8).toList();
  }

  String _countdown(DateTime when) {
    final diff = when.difference(DateTime.now());
    if (diff.isNegative) return 'now';
    if (diff.inDays >= 1) return '${diff.inDays}d ${diff.inHours % 24}h';
    if (diff.inHours >= 1) return '${diff.inHours}h ${diff.inMinutes % 60}m';
    return '${math.max(1, diff.inMinutes)}m';
  }

  Widget _buildNextUp(List<JobApplication> upcoming) {
    final page = _nextUpPage.clamp(0, upcoming.length - 1);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                const Text(
                  'Next up',
                  style: TextStyle(
                    fontFamily: TracklyTheme.fontDisplay,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: TracklyColors.text,
                  ),
                ),
                const Spacer(),
                Text(
                  '${page + 1} of ${upcoming.length}',
                  style: const TextStyle(
                    fontFamily: TracklyTheme.fontMono,
                    fontSize: 12,
                    color: TracklyColors.text3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 138,
            child: PageView.builder(
              controller: _nextUpController,
              padEnds: false,
              itemCount: upcoming.length,
              onPageChanged: (p) => setState(() => _nextUpPage = p),
              itemBuilder: (_, i) => Padding(
                padding: EdgeInsets.only(
                  left: i == 0 ? 20 : 6,
                  right: 6,
                ),
                child: _buildNextUpCard(upcoming[i]),
              ),
            ),
          ),
          if (upcoming.length > 1) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < upcoming.length; i++)
                  AnimatedContainer(
                    duration: TracklyTheme.standardDuration,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == page ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == page
                          ? TracklyColors.text
                          : TracklyColors.surface3,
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
    final when = job.nextDeadline!;
    final label = (job.nextDeadlineLabel ?? '').trim();
    final color = _statusColor(job.status);
    return GlassSurface(
      borderRadius: TracklyTheme.cardRadius,
      padding: const EdgeInsets.all(16),
      onTap: () => _openJobDetails(job),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration:
                          BoxDecoration(color: color, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        label.isEmpty ? job.status.label : label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  job.company,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: TracklyTheme.fontDisplay,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: TracklyColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  job.role,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: TracklyColors.text2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  DateFormat('EEE, MMM d · h:mm a').format(when),
                  style: const TextStyle(
                    fontFamily: TracklyTheme.fontMono,
                    fontSize: 11.5,
                    color: TracklyColors.text3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _countdown(when),
                style: const TextStyle(
                  fontFamily: TracklyTheme.fontMono,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: TracklyColors.text,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(TracklyTheme.pillRadius),
                ),
                child: const Text(
                  'Open',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------- banners

  Widget _buildScanProgressBanner(TracklyController ctrl) {
    final p = ctrl.scanProgress!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: GlassSurface(
        borderRadius: 18,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    p.message,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              'Checked: ${p.totalListed} • Skipped fingerprinted: ${p.skippedFingerprinted} • '
              'AI analyzed: ${p.analyzedWithAi}',
              style: const TextStyle(
                fontFamily: TracklyTheme.fontMono,
                fontSize: 11.5,
                color: TracklyColors.text3,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlertBanner({
    required String message,
    required bool isError,
    required VoidCallback onDismiss,
  }) {
    final fg = isError ? TracklyColors.rejected : TracklyColors.offer;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: GlassSurface(
        borderRadius: 18,
        borderColor: fg.withValues(alpha: 0.35),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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

    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 12),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: GlassSurface(
                    borderRadius: TracklyTheme.inputRadius,
                    padding: EdgeInsets.zero,
                    child: TextField(
                      controller: _searchController,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      decoration: InputDecoration(
                        hintText: 'Search company, role or note',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                PopupMenuButton<JobSortOption>(
                  tooltip: 'Sort jobs (${_sortOption.label})',
                  initialValue: _sortOption,
                  onSelected: (opt) => setState(() => _sortOption = opt),
                  itemBuilder: (_) => JobSortOption.values
                      .map(
                        (opt) => CheckedPopupMenuItem<JobSortOption>(
                          value: opt,
                          checked: _sortOption == opt,
                          child: Text(opt.label),
                        ),
                      )
                      .toList(),
                  child: GlassSurface(
                    borderRadius: TracklyTheme.inputRadius,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.sort_rounded, size: 20),
                        if (_sortOption != JobSortOption.latestUpdate) ...[
                          const SizedBox(width: 6),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 72),
                            child: Text(
                              _sortOption.shortLabel,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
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
                    color: _statusColor(status),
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

  Widget _buildJobCard(JobApplication job, int index) {
    final dateText = DateFormat('MMM d').format(job.lastUpdated);
    final accent = _statusColor(job.status);

    return GlassEntrance(
      key: ValueKey('job_${job.id}'),
      index: index,
      child: GlassSurface(
        borderRadius: TracklyTheme.cardRadius,
        onTap: () => _openJobDetails(job),
        onLongPress: () => _showJobActionPopup(job),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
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
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                            color: TracklyColors.text,
                          ),
                        ),
                      ),
                      if (job.isPriority) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.star_rounded,
                          size: 15,
                          color: TracklyColors.test,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    job.role,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: TracklyColors.text2,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                StatusPill(status: job.status),
                const SizedBox(height: 5),
                Text(
                  dateText,
                  style: const TextStyle(
                    fontFamily: TracklyTheme.fontMono,
                    fontSize: 11.5,
                    color: TracklyColors.text3,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------- board

  Widget _buildBoard(List<JobApplication> jobs) {
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        for (final status in JobStatus.values)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _buildBoardColumn(
              status,
              jobs.where((j) => j.status == status).toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildBoardColumn(JobStatus status, List<JobApplication> jobs) {
    final color = _statusColor(status);
    return Container(
      width: 270,
      decoration: BoxDecoration(
        color: TracklyColors.boardColumn,
        borderRadius: BorderRadius.circular(TracklyTheme.cardRadius),
        border: Border.all(color: TracklyColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration:
                      BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Text(
                  status.label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: TracklyColors.text,
                  ),
                ),
                const Spacer(),
                Text(
                  '${jobs.length}',
                  style: const TextStyle(
                    fontFamily: TracklyTheme.fontMono,
                    fontSize: 12,
                    color: TracklyColors.text3,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
              itemCount: jobs.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final job = jobs[i];
                return GlassSurface(
                  borderRadius: 18,
                  padding: const EdgeInsets.all(12),
                  onTap: () => _openJobDetails(job),
                  onLongPress: () => _showJobActionPopup(job),
                  child: Row(
                    children: [
                      CompanyLogoAvatar(
                        company: job.company,
                        domain: job.companyDomain,
                        accentColor: color,
                        size: 34,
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
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: TracklyColors.text2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ empty states

  Widget _buildEmptyState(TracklyController ctrl, bool hasJobsUnfiltered) {
    if (hasJobsUnfiltered) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.filter_list_off_rounded,
                size: 40,
                color: TracklyColors.text3,
              ),
              const SizedBox(height: 12),
              Text(
                _priorityOnly
                    ? 'No priority jobs yet. Long-press any job to mark it Priority.'
                    : 'No jobs match your current filter or search.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  height: 1.4,
                  color: TracklyColors.text2,
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () {
                  _searchController.clear();
                  setState(() {
                    _priorityOnly = false;
                    _selectedFilter = null;
                    _searchQuery = '';
                  });
                },
                child: const Text('Clear Filters'),
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: GlassSurface(
            borderRadius: TracklyTheme.tileRadius,
            padding: const EdgeInsets.fromLTRB(26, 28, 26, 26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const TracklyLogoMark(size: 56),
                const SizedBox(height: 18),
                const Text(
                  'Welcome to Trackly',
                  style: TextStyle(
                    fontFamily: TracklyTheme.fontDisplay,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                    color: TracklyColors.text,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Connect your Google account to automatically find jobs you applied to '
                  'and update statuses as replies arrive—synced automatically via Google Drive.',
                  textAlign: TextAlign.center,
                  style: TextStyle(height: 1.45, color: TracklyColors.text2),
                ),
                const SizedBox(height: 22),
                if (ctrl.user == null)
                  FilledButton.icon(
                    onPressed: ctrl.isSigningIn
                        ? null
                        : (ctrl.hasAppOAuthConfigured
                            ? ctrl.signInWithGoogle
                            : _openSettings),
                    icon: ctrl.isSigningIn
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          )
                        : const Icon(Icons.login_rounded),
                    label: Text(
                      ctrl.hasAppOAuthConfigured
                          ? 'Sign in with Google'
                          : 'Connect Google',
                    ),
                  )
                else
                  FilledButton.icon(
                    onPressed: ctrl.isScanning ? null : _handleScanEmails,
                    icon: const Icon(Icons.radar_rounded),
                    label: const Text('Scan My Emails'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Radial quick menu: actions fan out on an arc above a centre anchor.
/// Pops with the action key ('priority', 'edit', 'merge', 'details',
/// 'delete') or null when dismissed.
class _QuickMenu extends StatelessWidget {
  final JobApplication job;
  final bool canMerge;

  const _QuickMenu({required this.job, required this.canMerge});

  @override
  Widget build(BuildContext context) {
    final items = <_QuickItem>[
      _QuickItem(
        'priority',
        job.isPriority ? 'Unprioritize' : 'Priority',
        job.isPriority ? Icons.star_rounded : Icons.star_outline_rounded,
        TracklyColors.test,
      ),
      const _QuickItem('edit', 'Edit', Icons.edit_outlined, TracklyColors.text),
      if (canMerge)
        const _QuickItem(
            'merge', 'Merge', Icons.merge_type_rounded, TracklyColors.text),
      const _QuickItem(
          'details', 'Details', Icons.timeline_rounded, TracklyColors.text),
      const _QuickItem(
          'delete', 'Bin', Icons.delete_outline, TracklyColors.rejected),
    ];

    const radius = 132.0;
    const startDeg = 185.0;
    const endDeg = 355.0;

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          Center(
            child: SizedBox(
              width: radius * 2 + 120,
              height: radius + 190,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Centre: the job this menu belongs to.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CompanyLogoAvatar(
                          company: job.company,
                          domain: job.companyDomain,
                          accentColor: TracklyColors.text,
                          size: 64,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          job.company,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: TracklyTheme.fontDisplay,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: TracklyColors.text,
                          ),
                        ),
                        Text(
                          job.role,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: TracklyColors.text2,
                          ),
                        ),
                        const SizedBox(height: 6),
                        StatusPill(status: job.status),
                      ],
                    ),
                  ),
                  for (var i = 0; i < items.length; i++)
                    _arcItem(context, items[i], i, items.length, radius,
                        startDeg, endDeg),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _arcItem(
    BuildContext context,
    _QuickItem item,
    int i,
    int n,
    double radius,
    double startDeg,
    double endDeg,
  ) {
    final t = n == 1 ? 0.5 : i / (n - 1);
    final deg = startDeg + (endDeg - startDeg) * t;
    final rad = deg * math.pi / 180;
    // Arc centre sits near the bottom middle of the box (just above the logo).
    const boxHalfW = 132.0 + 60.0;
    const anchorFromBottom = 120.0;
    final boxH = radius + 190;
    final cx = boxHalfW;
    final cy = boxH - anchorFromBottom;
    final x = cx + radius * math.cos(rad);
    final y = cy + radius * math.sin(rad);
    const size = 56.0;
    return Positioned(
      left: x - size / 2,
      top: y - size / 2 - 14,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            label: item.label,
            child: GestureDetector(
              onTap: () => Navigator.of(context).pop(item.key),
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: TracklyColors.surface2,
                  shape: BoxShape.circle,
                  border: Border.all(color: TracklyColors.line2),
                ),
                child: Icon(item.icon, color: item.color, size: 24),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            item.label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: TracklyColors.text2,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickItem {
  final String key;
  final String label;
  final IconData icon;
  final Color color;

  const _QuickItem(this.key, this.label, this.icon, this.color);
}
