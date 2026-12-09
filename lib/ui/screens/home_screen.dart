import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/job_application.dart';
import '../../state/trackly_controller.dart';
import '../widgets/first_scan_dialog.dart';
import '../widgets/job_detail_sheet.dart';
import '../widgets/status_pill.dart';
import 'settings_screen.dart';
import 'trash_bin_screen.dart';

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

/// Main Trackly dashboard featuring 1-tap Scan/Stop, automatic Google Drive
/// sync, Priority tracking (including rejected priority alerts), quick-action
/// card popups, sort options, and redesigned application cards.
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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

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
      MaterialPageRoute(
        builder: (_) => SettingsScreen(controller: widget.controller),
      ),
    );
  }

  void _openTrashBin() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TrashBinScreen(controller: widget.controller),
      ),
    );
  }

  void _openJobDetails(JobApplication job) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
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

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        title: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          liveJob.company,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (liveJob.isPriority) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.star_rounded,
                          size: 18,
                          color: Colors.amber.shade700,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    liveJob.role,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w400,
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusPill(status: liveJob.status),
          ],
        ),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (liveJob.latestNote.isNotEmpty) ...[
                Text(
                  liveJob.latestNote,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 12),
              ] else
                const SizedBox(height: 4),
              FilledButton.tonalIcon(
                onPressed: () => Navigator.of(ctx).pop('priority'),
                icon: Icon(
                  liveJob.isPriority
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                  color: liveJob.isPriority ? Colors.amber.shade700 : null,
                ),
                label: Text(
                  liveJob.isPriority
                      ? 'Remove from Priority'
                      : 'Mark as Priority',
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(ctx).pop('edit'),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit Company & Role'),
              ),
              if (hasOtherJobs) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(ctx).pop('merge'),
                  icon: const Icon(Icons.merge_type_rounded),
                  label: const Text('Merge Duplicate'),
                ),
              ],
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(ctx).pop('details'),
                icon: const Icon(Icons.timeline_rounded),
                label: const Text('Timeline, Status & Notes'),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => Navigator.of(ctx).pop('delete'),
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                label: const Text(
                  'Move to Delete Bin',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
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

        final isNarrow = MediaQuery.sizeOf(context).width < 390;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 12,
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.work_history_rounded,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 8),
                const Flexible(
                  child: Text(
                    'Trackly',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ctrl.isScanning
                    ? FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Theme.of(context).colorScheme.error,
                          foregroundColor:
                              Theme.of(context).colorScheme.onError,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        onPressed: ctrl.isStoppingScan ? null : ctrl.stopScan,
                        icon: ctrl.isStoppingScan
                            ? SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Theme.of(context).colorScheme.onError,
                                ),
                              )
                            : const Icon(Icons.stop_rounded, size: 18),
                        label: Text(
                          ctrl.isStoppingScan ? 'Stopping...' : 'Stop',
                        ),
                      )
                    : FilledButton.icon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        onPressed: _handleScanEmails,
                        icon: const Icon(Icons.mark_email_read_outlined,
                            size: 18),
                        label: Text(isNarrow ? 'Scan' : 'Scan Emails'),
                      ),
              ),
              IconButton(
                tooltip: 'Settings',
                onPressed: _openSettings,
                icon: const Icon(Icons.settings_outlined),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: !ctrl.isInitialized
              ? const Center(child: CircularProgressIndicator())
              : Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 920),
                    child: Column(
                      children: [
                        if (ctrl.isScanning && ctrl.scanProgress != null)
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
                        if (allJobs.isNotEmpty) _buildPipelineSummary(ctrl),
                        _buildSearchAndFilters(allJobs),
                        Expanded(
                          child: filteredJobs.isEmpty
                              ? _buildEmptyState(ctrl, allJobs.isNotEmpty)
                              : RefreshIndicator(
                                  onRefresh: () async {
                                    if (ctrl.user == null) {
                                      _openSettings();
                                      return;
                                    }
                                    if (!ctrl.isScanning) {
                                      await _handleScanEmails();
                                    }
                                  },
                                  child: ListView.separated(
                                    physics:
                                        const AlwaysScrollableScrollPhysics(),
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      6,
                                      16,
                                      24,
                                    ),
                                    itemCount: filteredJobs.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 10),
                                    itemBuilder: (_, index) =>
                                        _buildJobCard(filteredJobs[index]),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }

  Widget _buildPipelineSummary(TracklyController ctrl) {
    final jobs = ctrl.data.jobs;
    final activeCount = jobs
        .where((j) =>
            j.status == JobStatus.test ||
            j.status == JobStatus.interview ||
            j.status == JobStatus.offer)
        .length;
    final priorityCount = jobs.where((j) => j.isPriority).length;
    final priorityRejected = jobs
        .where((j) => j.isPriority && j.status == JobStatus.rejected)
        .length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest
              .withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _summaryStat(
              icon: Icons.work_outline_rounded,
              label: '${jobs.length} Total',
            ),
            _summaryStat(
              icon: Icons.trending_up_rounded,
              label: '$activeCount In Progress',
              color: Colors.purple,
            ),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() {
                _priorityOnly = !_priorityOnly;
                _selectedFilter = null;
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: _summaryStat(
                  icon: Icons.star_rounded,
                  label: priorityRejected > 0
                      ? '$priorityCount Priority ($priorityRejected rejected)'
                      : '$priorityCount Priority',
                  color: priorityRejected > 0
                      ? Colors.red.shade600
                      : Colors.amber.shade700,
                ),
              ),
            ),
            if (ctrl.autoScanEnabled)
              _summaryStat(
                icon: Icons.schedule_rounded,
                label: 'Auto ${ctrl.autoScanIntervalMinutes}m',
                color: Colors.green.shade700,
              )
            else if (ctrl.isSyncing)
              _summaryStat(
                icon: Icons.cloud_sync_outlined,
                label: 'Syncing Drive...',
                color: Theme.of(context).colorScheme.primary,
              ),
            if (ctrl.data.trashedJobs.isNotEmpty)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: _openTrashBin,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: _summaryStat(
                    icon: Icons.delete_outline_rounded,
                    label: 'Bin (${ctrl.data.trashedJobs.length})',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _summaryStat({
    required IconData icon,
    required String label,
    Color? color,
  }) {
    final effectiveColor =
        color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: effectiveColor),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: effectiveColor,
          ),
        ),
      ],
    );
  }

  Widget _buildScanProgressBanner(TracklyController ctrl) {
    final p = ctrl.scanProgress!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: Theme.of(context)
          .colorScheme
          .primaryContainer
          .withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  p.message,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Checked: ${p.totalListed} • Skipped fingerprinted: ${p.skippedFingerprinted} • '
            'AI analyzed: ${p.analyzedWithAi}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildAlertBanner({
    required String message,
    required bool isError,
    required VoidCallback onDismiss,
  }) {
    final bg = isError
        ? Colors.red.withValues(alpha: 0.10)
        : Colors.green.withValues(alpha: 0.10);
    final fg = isError ? Colors.red.shade800 : Colors.green.shade800;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: fg.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_outline,
            color: fg,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: TextStyle(color: fg))),
          IconButton(
            icon: Icon(Icons.close, size: 18, color: fg),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndFilters(List<JobApplication> allJobs) {
    int countFor(JobStatus status) =>
        allJobs.where((j) => j.status == status).length;
    final priorityCount = allJobs.where((j) => j.isPriority).length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Search company, role, or update note...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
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
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.sort_rounded, size: 20),
                      if (_sortOption != JobSortOption.latestUpdate) ...[
                        const SizedBox(width: 4),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 70),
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
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  selected: !_priorityOnly && _selectedFilter == null,
                  label: Text('All (${allJobs.length})'),
                  onSelected: (_) => setState(() {
                    _priorityOnly = false;
                    _selectedFilter = null;
                  }),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  selected: _priorityOnly,
                  label: Text('Priority ($priorityCount)'),
                  avatar: Icon(
                    Icons.star_rounded,
                    size: 16,
                    color: Colors.amber.shade700,
                  ),
                  onSelected: (_) => setState(() {
                    _priorityOnly = !_priorityOnly;
                    if (_priorityOnly) _selectedFilter = null;
                  }),
                ),
                const SizedBox(width: 8),
                ...JobStatus.values.map((status) {
                  final count = countFor(status);
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      selected: !_priorityOnly && _selectedFilter == status,
                      label: Text('${status.label} ($count)'),
                      avatar: Icon(status.icon, size: 16, color: status.color),
                      onSelected: (_) => setState(() {
                        _priorityOnly = false;
                        _selectedFilter =
                            _selectedFilter == status ? null : status;
                      }),
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildJobCard(JobApplication job) {
    final dateText = DateFormat('MMM d').format(job.lastUpdated);
    final initial =
        job.company.trim().isNotEmpty ? job.company.trim()[0].toUpperCase() : '?';
    final isPriorityRejected =
        job.isPriority && job.status == JobStatus.rejected;
    final borderColor = isPriorityRejected
        ? Colors.red.withValues(alpha: 0.55)
        : (job.isPriority
            ? Colors.amber.shade600.withValues(alpha: 0.7)
            : Theme.of(context).colorScheme.outlineVariant);

    return Card(
      elevation: 0,
      color: job.isPriority
          ? Colors.amber.withValues(alpha: 0.04)
          : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: borderColor,
          width: job.isPriority ? 1.4 : 1.0,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openJobDetails(job),
        onLongPress: () => _showJobActionPopup(job),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: job.status.color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      initial,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: job.status.color,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                job.company,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (job.isPriority) ...[
                              const SizedBox(width: 5),
                              Icon(
                                Icons.star_rounded,
                                size: 16,
                                color: Colors.amber.shade700,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          job.role,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      StatusPill(status: job.status),
                      const SizedBox(height: 4),
                      Text(
                        dateText,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      job.latestNote.isNotEmpty
                          ? job.latestNote
                          : 'Applied on ${DateFormat('MMM d').format(job.appliedDate)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: isPriorityRejected
                                ? Colors.red.shade400
                                : Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                            fontWeight: isPriorityRejected
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                    ),
                  ),
                  if (job.timeline.length > 1) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${job.timeline.length} updates',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(TracklyController ctrl, bool hasJobsUnfiltered) {
    if (hasJobsUnfiltered) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.filter_list_off_rounded, size: 48),
            const SizedBox(height: 12),
            Text(
              _priorityOnly
                  ? 'No priority jobs yet. Long-press any job card to mark it Priority.'
                  : 'No jobs match your current filter or search.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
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
      );
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.mark_email_unread_outlined,
              size: 48,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              'Welcome to Trackly',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Connect your Google account to automatically find jobs you applied to '
              'and update statuses as replies arrive—synced automatically via Google Drive.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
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
                              color: Colors.white,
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
                    icon: const Icon(Icons.search_rounded),
                    label: const Text('Scan My Emails'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
