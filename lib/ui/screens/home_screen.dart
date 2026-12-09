import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../models/job_application.dart';
import '../../state/trackly_controller.dart';
import '../widgets/add_job_dialog.dart';
import '../widgets/first_scan_dialog.dart';
import '../widgets/job_detail_sheet.dart';
import '../widgets/status_pill.dart';
import 'settings_screen.dart';

enum JobSortOption {
  latestUpdate('Latest Update', 'Latest'),
  dateApplied('Date Applied', 'Applied'),
  companyAZ('Company A–Z', 'A–Z'),
  activeFirst('Active First', 'Active');

  final String label;
  final String shortLabel;

  const JobSortOption(this.label, this.shortLabel);
}

/// Main Trackly dashboard showing job applications, status pills right next
/// to each role, filter tabs, sort menu, Google Drive sync, and Scan action.
class HomeScreen extends StatefulWidget {
  final TracklyController controller;

  const HomeScreen({super.key, required this.controller});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  JobStatus? _selectedFilter;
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
          content: Text('Sign in with Google in Settings first to scan Gmail.'),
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

  Future<void> _handleAddManualJob() async {
    final input = await showDialog<ManualJobInput>(
      context: context,
      builder: (_) => const AddJobDialog(),
    );
    if (input != null) {
      await widget.controller.addManualJob(
        company: input.company,
        role: input.role,
        status: input.status,
        appliedDate: input.appliedDate,
        note: input.note,
      );
    }
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(controller: widget.controller),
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
          if (_selectedFilter != null && job.status != _selectedFilter) {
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
              if (ctrl.user != null)
                IconButton(
                  tooltip: ctrl.isSyncing
                      ? 'Syncing Google Drive...'
                      : 'Sync with Google Drive',
                  onPressed: ctrl.isSyncing
                      ? null
                      : () => ctrl.syncWithDrive(silent: false),
                  icon: ctrl.isSyncing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.cloud_done_outlined),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: ctrl.isScanning ? null : _handleScanEmails,
                  icon: ctrl.isScanning
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.mark_email_read_outlined, size: 18),
                  label: Text(
                    ctrl.isScanning
                        ? 'Scanning...'
                        : (MediaQuery.sizeOf(context).width < 390
                            ? 'Scan'
                            : 'Scan Emails'),
                  ),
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
                                      8,
                                      16,
                                      88,
                                    ),
                                    itemCount: filteredJobs.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 8),
                                    itemBuilder: (_, index) =>
                                        _buildJobCard(filteredJobs[index]),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _handleAddManualJob,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add Job'),
          ),
        );
      },
    );
  }

  Widget _buildScanProgressBanner(TracklyController ctrl) {
    final p = ctrl.scanProgress!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.45),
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
          Expanded(
            child: Text(message, style: TextStyle(color: fg)),
          ),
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

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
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
                      borderRadius: BorderRadius.circular(12),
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
                    borderRadius: BorderRadius.circular(12),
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
                  selected: _selectedFilter == null,
                  label: Text('All (${allJobs.length})'),
                  onSelected: (_) => setState(() => _selectedFilter = null),
                ),
                const SizedBox(width: 8),
                ...JobStatus.values.map((status) {
                  final count = countFor(status);
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      selected: _selectedFilter == status,
                      label: Text('${status.label} ($count)'),
                      avatar: Icon(status.icon, size: 16, color: status.color),
                      onSelected: (_) => setState(() {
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
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openJobDetails(job),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          job.company,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          job.role,
                          style: TextStyle(
                            fontSize: 14,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  StatusPill(status: job.status),
                ],
              ),
              const SizedBox(height: 8),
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
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                  const SizedBox(width: 8),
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
            const Text('No jobs match your current filter or search.'),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () {
                _searchController.clear();
                setState(() {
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
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 96),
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
              'and update statuses as replies arrive—synced via Google Drive.',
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
                    onPressed: _handleScanEmails,
                    icon: const Icon(Icons.search_rounded),
                    label: const Text('Scan My Emails'),
                  ),
                OutlinedButton.icon(
                  onPressed: _handleAddManualJob,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add Job Manually'),
                ),
                TextButton.icon(
                  onPressed: ctrl.loadSampleJobs,
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('Preview Sample Data'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
