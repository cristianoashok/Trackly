import 'dart:ui' show FontFeature;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/job_application.dart';
import '../../services/company_info_service.dart';
import '../../state/trackly_controller.dart';
import '../theme/trackly_theme.dart';
import 'company_logo_avatar.dart';
import 'glass_surface.dart';
import 'nocturne_widgets.dart';
import 'status_pill.dart';

/// Job detail sheet (Nocturne): one scroll — Company, Timeline, Notes — with a
/// pinned glass footer. Behaviour and controller calls are unchanged.
class JobDetailSheet extends StatefulWidget {
  final JobApplication job;
  final TracklyController controller;
  final CompanyInfoService? companyInfoService;

  const JobDetailSheet({
    super.key,
    required this.job,
    required this.controller,
    this.companyInfoService,
  });

  @override
  State<JobDetailSheet> createState() => _JobDetailSheetState();
}

class _JobDetailSheetState extends State<JobDetailSheet> {
  late TextEditingController _notesController;
  late CompanyInfoService _companyService;
  late Future<CompanyProfile?> _companyFuture;
  String _loadedCompanyName = '';

  @override
  void initState() {
    super.initState();
    _notesController = TextEditingController(text: widget.job.personalNotes);
    _companyService = widget.companyInfoService ?? CompanyInfoService();
    _loadedCompanyName = widget.job.company;
    _companyFuture = _companyService.fetchCompanyProfile(_loadedCompanyName);
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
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

  Future<void> _showEditDialog(JobApplication liveJob) async {
    final result = await showEditJobDetailsDialog(context, liveJob);
    if (result == null || !mounted) return;
    await widget.controller.updateJobDetails(
      jobId: liveJob.id,
      company: result.company,
      role: result.role,
    );
    if (result.company != _loadedCompanyName && mounted) {
      setState(() {
        _loadedCompanyName = result.company;
        _companyFuture = _companyService.fetchCompanyProfile(result.company);
      });
    }
  }

  Future<void> _openExternalLink(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null ||
        (uri.scheme != 'https' &&
            uri.scheme != 'http' &&
            uri.scheme != 'mailto')) {
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _showMergeDialog(JobApplication liveJob) async {
    final duplicate = await showMergeDuplicateDialog(
      context,
      primaryJob: liveJob,
      allJobs: widget.controller.data.jobs,
    );
    if (duplicate == null || !mounted) return;
    await widget.controller.mergeJobs(
      primaryJobId: liveJob.id,
      duplicateJobId: duplicate.id,
    );
    if (!mounted) return;
    final refreshed = widget.controller.data.jobs.firstWhere(
      (j) => j.id == liveJob.id,
      orElse: () => liveJob,
    );
    _notesController.text = refreshed.personalNotes;
  }

  Future<void> _confirmDelete(JobApplication liveJob) async {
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
      await widget.controller.deleteJob(liveJob.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 26, bottom: 12),
      child: Text(
        text,
        style: const TextStyle(
          fontFamily: TracklyTheme.fontDisplay,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: TracklyColors.text,
        ),
      ),
    );
  }

  Widget _card({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: TracklyColors.surface1,
        borderRadius: BorderRadius.circular(TracklyTheme.cardRadius),
        border: Border.all(color: TracklyColors.line),
      ),
      child: child,
    );
  }

  Widget _linkRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: TracklyColors.text3),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 13, color: TracklyColors.text),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionableLinksCard(JobApplication job, DateFormat dateFmt) {
    final hasDeadline =
        job.nextDeadline != null || (job.nextDeadlineLabel ?? '').isNotEmpty;
    final hasMeeting = (job.meetingUrl ?? '').isNotEmpty;
    final hasRecruiter = (job.recruiterName ?? '').isNotEmpty ||
        (job.recruiterEmail ?? '').isNotEmpty;
    final hasPortal = (job.portalUrl ?? '').isNotEmpty;

    if (!hasDeadline && !hasMeeting && !hasRecruiter && !hasPortal) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Deadlines, recruiter and links',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color: TracklyColors.text,
              ),
            ),
            if (hasDeadline)
              _linkRow(
                Icons.event_rounded,
                [
                  if ((job.nextDeadlineLabel ?? '').isNotEmpty)
                    job.nextDeadlineLabel!,
                  if (job.nextDeadline != null)
                    dateFmt.format(job.nextDeadline!),
                ].join(' • '),
              ),
            if (hasRecruiter)
              _linkRow(
                Icons.person_outline_rounded,
                [
                  if ((job.recruiterName ?? '').isNotEmpty) job.recruiterName!,
                  if ((job.recruiterEmail ?? '').isNotEmpty)
                    job.recruiterEmail!,
                ].join(' • '),
              ),
            if (hasMeeting ||
                (job.recruiterEmail ?? '').isNotEmpty ||
                hasPortal) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (hasMeeting)
                    FilledButton.icon(
                      onPressed: () => _openExternalLink(job.meetingUrl!),
                      icon: const Icon(Icons.video_call_outlined, size: 18),
                      label: const Text('Open test / call'),
                    ),
                  if ((job.recruiterEmail ?? '').isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () => _openExternalLink(
                        'mailto:${job.recruiterEmail!}',
                      ),
                      icon: const Icon(Icons.mail_outline_rounded, size: 18),
                      label: const Text('Email recruiter'),
                    ),
                  if (hasPortal)
                    OutlinedButton.icon(
                      onPressed: () => _openExternalLink(job.portalUrl!),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: const Text('Open portal'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAboutCompanyCard(String companyName) {
    return FutureBuilder<CompanyProfile?>(
      future: _companyFuture,
      builder: (context, snapshot) {
        final profile = snapshot.data;
        final isLoading = snapshot.connectionState == ConnectionState.waiting;
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'About $companyName',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: TracklyColors.text,
                      ),
                    ),
                  ),
                  if (profile?.ticker != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: TracklyColors.tint(TracklyColors.offer, 0.14),
                        borderRadius:
                            BorderRadius.circular(TracklyTheme.pillRadius),
                        border: Border.all(color: TracklyColors.offer),
                      ),
                      child: Text(
                        profile!.ticker!,
                        style: const TextStyle(
                          fontFamily: TracklyTheme.fontMono,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: TracklyColors.offer,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              AnimatedSwitcher(
                duration: TracklyTheme.standardDuration,
                switchInCurve: TracklyTheme.smoothCurve,
                child: isLoading
                    ? const Row(
                        key: ValueKey('loading'),
                        children: [
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Looking up company overview...',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: TracklyColors.text2,
                            ),
                          ),
                        ],
                      )
                    : profile == null
                        ? Text(
                            key: const ValueKey('empty'),
                            'Public overview and stock numbers aren\'t listed for $companyName yet.',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: TracklyColors.text3,
                            ),
                          )
                        : Column(
                            key: const ValueKey('loaded'),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profile.simpleDescription,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  height: 1.45,
                                  color: TracklyColors.text2,
                                ),
                              ),
                              if (profile.hasFacts) ...[
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    if (profile.industry != null)
                                      _factPill('What they do', profile.industry!),
                                    if (profile.headquarters != null)
                                      _factPill('HQ', profile.headquarters!),
                                    if (profile.founded != null)
                                      _factPill('Founded', profile.founded!),
                                    if (profile.employees != null)
                                      _factPill('Size', '${profile.employees!} staff'),
                                    if (profile.sharePrice != null)
                                      _factPill('Share price', profile.sharePrice!),
                                    if (profile.revenue != null)
                                      _factPill('Revenue', profile.revenue!),
                                    if (profile.netIncome != null)
                                      _factPill('Last profit', profile.netIncome!),
                                  ],
                                ),
                              ],
                            ],
                          ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _factPill(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: TracklyColors.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: TracklyColors.line),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 12, color: TracklyColors.text),
          children: [
            TextSpan(
              text: '$label  ',
              style: const TextStyle(color: TracklyColors.text3),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimeline(JobApplication liveJob, DateFormat dateFmt) {
    if (liveJob.timeline.isEmpty) {
      return const Text(
        'No timeline events recorded yet.',
        style: TextStyle(color: TracklyColors.text3),
      );
    }
    final events = liveJob.timeline.reversed.toList();
    return Column(
      children: [
        for (var i = 0; i < events.length; i++)
          _timelineItem(events[i], dateFmt, i == events.length - 1),
      ],
    );
  }

  Widget _timelineItem(JobTimelineEvent event, DateFormat dateFmt, bool last) {
    final accent = _statusColor(event.status);
    final evidence = (event.evidenceQuote ?? '').trim();
    final isRejected = event.status == JobStatus.rejected;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                const SizedBox(height: 4),
                Container(
                  width: 12,
                  height: 12,
                  decoration:
                      BoxDecoration(color: accent, shape: BoxShape.circle),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 1.5,
                      margin: const EdgeInsets.only(top: 4),
                      color: TracklyColors.line2,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          event.status.label,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        dateFmt.format(event.date),
                        style: const TextStyle(
                          fontFamily: TracklyTheme.fontMono,
                          fontSize: 11,
                          color: TracklyColors.text3,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  if (event.note.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      event.note,
                      style: const TextStyle(
                        height: 1.4,
                        color: TracklyColors.text2,
                      ),
                    ),
                  ],
                  if (evidence.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: TracklyColors.surface2,
                        borderRadius: BorderRadius.circular(12),
                        border: Border(
                          left: BorderSide(color: accent, width: 3),
                        ),
                      ),
                      child: Text(
                        isRejected
                            ? 'Email line: "$evidence"'
                            : 'Matched line: "$evidence"',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontStyle: FontStyle.italic,
                          height: 1.4,
                          color: TracklyColors.text2,
                        ),
                      ),
                    ),
                  ],
                  if (event.emailSubject != null &&
                      event.emailSubject!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Email: ${event.emailSubject}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: TracklyColors.text3,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final liveJob = widget.controller.data.jobs.firstWhere(
          (j) => j.id == widget.job.id,
          orElse: () => widget.job,
        );
        final dateFmt = DateFormat('MMM d, yyyy • h:mm a');
        final hasOtherJobs = widget.controller.data.jobs.length > 1;
        final bottomInset = MediaQuery.of(context).viewInsets.bottom;

        return SafeArea(
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 38,
                            height: 4,
                            margin: const EdgeInsets.only(bottom: 18),
                            decoration: BoxDecoration(
                              color: TracklyColors.line2,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            CompanyLogoAvatar(
                              company: liveJob.company,
                              domain: liveJob.companyDomain,
                              accentColor: _statusColor(liveJob.status),
                              size: 56,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    liveJob.company,
                                    style: const TextStyle(
                                      fontFamily: TracklyTheme.fontDisplay,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.4,
                                      color: TracklyColors.text,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    liveJob.role,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: TracklyColors.text2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            NocturneIconButton(
                              size: 40,
                              icon: liveJob.isPriority
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              color: liveJob.isPriority
                                  ? TracklyColors.test
                                  : TracklyColors.text,
                              tooltip: liveJob.isPriority
                                  ? 'Remove priority'
                                  : 'Mark as priority',
                              onPressed: () => widget.controller
                                  .toggleJobPriority(liveJob.id),
                            ),
                            const SizedBox(width: 8),
                            NocturneIconButton(
                              size: 40,
                              icon: Icons.edit_outlined,
                              tooltip: 'Edit company and role',
                              onPressed: () => _showEditDialog(liveJob),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final status in JobStatus.values)
                              NocturnePill(
                                label: status.label,
                                color: _statusColor(status),
                                selected: liveJob.status == status,
                                onTap: () async {
                                  if (status == liveJob.status) return;
                                  await widget.controller.updateJobStatus(
                                    jobId: liveJob.id,
                                    newStatus: status,
                                  );
                                },
                              ),
                          ],
                        ),
                        _sectionTitle('Company'),
                        _buildActionableLinksCard(liveJob, dateFmt),
                        _buildAboutCompanyCard(liveJob.company),
                        _sectionTitle('Timeline'),
                        _buildTimeline(liveJob, dateFmt),
                        _sectionTitle('Notes'),
                        TextField(
                          controller: _notesController,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            hintText:
                                'Recruiter name, salary range, interview prep...',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  decoration: const BoxDecoration(
                    color: TracklyColors.glass,
                    border: Border(
                      top: BorderSide(color: TracklyColors.line),
                    ),
                  ),
                  child: Row(
                    children: [
                      NocturneIconButton(
                        icon: Icons.delete_outline,
                        tooltip: 'Move to Bin',
                        color: TracklyColors.rejected,
                        borderColor:
                            TracklyColors.rejected.withValues(alpha: 0.4),
                        onPressed: () => _confirmDelete(liveJob),
                      ),
                      if (hasOtherJobs) ...[
                        const SizedBox(width: 10),
                        NocturneIconButton(
                          icon: Icons.merge_type_rounded,
                          tooltip: 'Merge duplicate',
                          onPressed: () => _showMergeDialog(liveJob),
                        ),
                      ],
                      const SizedBox(width: 14),
                      Expanded(
                        child: FilledButton(
                          onPressed: () async {
                            await widget.controller.updatePersonalNotes(
                              jobId: liveJob.id,
                              personalNotes: _notesController.text,
                            );
                            if (context.mounted) Navigator.of(context).pop();
                          },
                          child: const Text('Save notes'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Opens a shared dialog to edit [job]'s company and role.
Future<({String company, String role})?> showEditJobDetailsDialog(
  BuildContext context,
  JobApplication job,
) {
  return showDialog<({String company, String role})>(
    context: context,
    builder: (_) => EditJobDetailsDialog(
      initialCompany: job.company,
      initialRole: job.role,
    ),
  );
}

/// Opens a shared dialog to pick a duplicate entry to merge into [primaryJob].
Future<JobApplication?> showMergeDuplicateDialog(
  BuildContext context, {
  required JobApplication primaryJob,
  required List<JobApplication> allJobs,
}) {
  final otherJobs = allJobs.where((j) => j.id != primaryJob.id).toList();
  if (otherJobs.isEmpty) return Future.value(null);
  return showDialog<JobApplication>(
    context: context,
    builder: (_) => MergeDuplicateDialog(
      primaryJob: primaryJob,
      candidates: otherJobs,
    ),
  );
}

class EditJobDetailsDialog extends StatefulWidget {
  final String initialCompany;
  final String initialRole;

  const EditJobDetailsDialog({
    super.key,
    required this.initialCompany,
    required this.initialRole,
  });

  @override
  State<EditJobDetailsDialog> createState() => _EditJobDetailsDialogState();
}

class _EditJobDetailsDialogState extends State<EditJobDetailsDialog> {
  late final TextEditingController _companyController;
  late final TextEditingController _roleController;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _companyController = TextEditingController(text: widget.initialCompany);
    _roleController = TextEditingController(text: widget.initialRole);
  }

  @override
  void dispose() {
    _companyController.dispose();
    _roleController.dispose();
    super.dispose();
  }

  void _save() {
    final company = _companyController.text.trim();
    if (company.isEmpty) {
      setState(() => _errorText = 'Company name cannot be empty.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop((
      company: company,
      role: _roleController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit job'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _companyController,
              decoration: InputDecoration(
                labelText: 'Company',
                errorText: _errorText,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _roleController,
              decoration: const InputDecoration(
                labelText: 'Role',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            FocusManager.instance.primaryFocus?.unfocus();
            Navigator.of(context).pop();
          },
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class MergeDuplicateDialog extends StatefulWidget {
  final JobApplication primaryJob;
  final List<JobApplication> candidates;

  const MergeDuplicateDialog({
    super.key,
    required this.primaryJob,
    required this.candidates,
  });

  @override
  State<MergeDuplicateDialog> createState() => _MergeDuplicateDialogState();
}

class _MergeDuplicateDialogState extends State<MergeDuplicateDialog> {
  final _filterController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  static String _norm(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  @override
  Widget build(BuildContext context) {
    final primaryNorm = _norm(widget.primaryJob.company);
    final sorted = List<JobApplication>.from(widget.candidates)
      ..sort((a, b) {
        final aNorm = _norm(a.company);
        final bNorm = _norm(b.company);
        final aLikely = aNorm.isNotEmpty &&
            (aNorm.contains(primaryNorm) || primaryNorm.contains(aNorm));
        final bLikely = bNorm.isNotEmpty &&
            (bNorm.contains(primaryNorm) || primaryNorm.contains(bNorm));
        if (aLikely != bLikely) return aLikely ? -1 : 1;
        return b.lastUpdated.compareTo(a.lastUpdated);
      });

    final visible = sorted.where((job) {
      if (_query.trim().isEmpty) return true;
      final q = _query.trim().toLowerCase();
      return job.company.toLowerCase().contains(q) ||
          job.role.toLowerCase().contains(q);
    }).toList();

    return AlertDialog(
      title: Text('Merge into ${widget.primaryJob.company}'),
      content: SizedBox(
        width: 440,
        height: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pick a duplicate entry to combine its timeline and status into this job:',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _filterController,
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'Filter jobs',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: visible.isEmpty
                  ? const Center(child: Text('No matching jobs found.'))
                  : ListView.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 2),
                      itemBuilder: (_, index) {
                        final candidate = visible[index];
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          leading: CompanyLogoAvatar(
                            company: candidate.company,
                            domain: candidate.companyDomain,
                            accentColor: TracklyColors.text3,
                            size: 36,
                          ),
                          title: Text(
                            candidate.company,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            candidate.role,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: StatusPill(status: candidate.status),
                          onTap: () {
                            FocusManager.instance.primaryFocus?.unfocus();
                            Navigator.of(context).pop(candidate);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            FocusManager.instance.primaryFocus?.unfocus();
            Navigator.of(context).pop();
          },
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
