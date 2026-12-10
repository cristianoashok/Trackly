import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/job_application.dart';
import '../../services/company_info_service.dart';
import '../../state/trackly_controller.dart';
import 'company_logo_avatar.dart';
import 'glass_surface.dart';
import 'status_pill.dart';
import '../theme/trackly_theme.dart';

/// Modal details sheet showing company background, status dropdown, timeline
/// events (with matched email lines), edit/merge actions, and personal notes.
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
      padding: const EdgeInsets.only(bottom: 16),
      child: GlassSurface(
        borderRadius: 16,
        tintColor: Theme.of(context).colorScheme.primary,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.link_rounded,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                const Text(
                  'Deadlines, Recruiter & Links',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
              ],
            ),
            if (hasDeadline) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(Icons.event_rounded, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      [
                        if ((job.nextDeadlineLabel ?? '').isNotEmpty)
                          job.nextDeadlineLabel!,
                        if (job.nextDeadline != null)
                          dateFmt.format(job.nextDeadline!),
                      ].join(' • '),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (hasRecruiter) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.person_outline_rounded, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      [
                        if ((job.recruiterName ?? '').isNotEmpty)
                          job.recruiterName!,
                        if ((job.recruiterEmail ?? '').isNotEmpty)
                          job.recruiterEmail!,
                      ].join(' • '),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ],
            if (hasMeeting ||
                (job.recruiterEmail ?? '').isNotEmpty ||
                hasPortal) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (hasMeeting)
                    FilledButton.tonalIcon(
                      onPressed: () => _openExternalLink(job.meetingUrl!),
                      icon: const Icon(Icons.video_call_outlined, size: 18),
                      label: const Text('Open Test / Call'),
                    ),
                  if ((job.recruiterEmail ?? '').isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () => _openExternalLink(
                        'mailto:${job.recruiterEmail!}',
                      ),
                      icon: const Icon(Icons.mail_outline_rounded, size: 18),
                      label: const Text('Email Recruiter'),
                    ),
                  if (hasPortal)
                    OutlinedButton.icon(
                      onPressed: () => _openExternalLink(job.portalUrl!),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: const Text('Open Portal'),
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
        return GlassSurface(
          borderRadius: 16,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.business_rounded,
                    size: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'About $companyName',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  if (profile?.ticker != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: TracklyColors.offer.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: TracklyColors.offer.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Text(
                        profile!.ticker!,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).brightness == Brightness.dark
                              ? TracklyColors.offer
                              : TracklyColors.offer,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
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
                            'Looking up simple company overview...',
                            style: TextStyle(fontSize: 12.5),
                          ),
                        ],
                      )
                    : profile == null
                        ? Text(
                            key: const ValueKey('empty'),
                            'Public overview and stock numbers aren\'t listed for $companyName yet.',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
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
                                ),
                              ),
                              if (profile.hasFacts) ...[
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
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
                                      _factPill('Share Price', profile.sharePrice!),
                                    if (profile.revenue != null)
                                      _factPill('Revenue', profile.revenue!),
                                    if (profile.netIncome != null)
                                      _factPill('Last Profit', profile.netIncome!),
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
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      child: RichText(
        text: TextSpan(
          style: Theme.of(context).textTheme.bodySmall,
          children: [
            TextSpan(
              text: '$label: ',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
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

        return SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 16,
              bottom: MediaQuery.of(context).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant
                            .withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      CompanyLogoAvatar(
                        company: liveJob.company,
                        domain: liveJob.companyDomain,
                        accentColor: StatusPill.readableAccent(
                          liveJob.status,
                          Theme.of(context).brightness,
                        ),
                        size: 46,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              liveJob.company,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              liveJob.role,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: liveJob.isPriority
                            ? 'Remove Priority'
                            : 'Mark as Priority',
                        onPressed: () =>
                            widget.controller.toggleJobPriority(liveJob.id),
                        icon: Icon(
                          liveJob.isPriority
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color:
                              liveJob.isPriority ? TracklyColors.test : null,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Edit Company & Role',
                        onPressed: () => _showEditDialog(liveJob),
                        icon: const Icon(Icons.edit_outlined, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<JobStatus>(
                    key: ValueKey(liveJob.status),
                    initialValue: liveJob.status,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Update Status',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: JobStatus.values.map((status) {
                      return DropdownMenuItem<JobStatus>(
                        value: status,
                        child: Row(
                          children: [
                            Icon(status.icon, size: 18, color: StatusPill.readableAccent(status, Brightness.dark)),
                            const SizedBox(width: 10),
                            Text(
                              status.label,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: StatusPill.readableAccent(status, Brightness.dark),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                    onChanged: (newStatus) async {
                      if (newStatus == null || newStatus == liveJob.status) {
                        return;
                      }
                      await widget.controller.updateJobStatus(
                        jobId: liveJob.id,
                        newStatus: newStatus,
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  _buildActionableLinksCard(liveJob, dateFmt),
                  _buildAboutCompanyCard(liveJob.company),
                  const SizedBox(height: 20),
                  Text(
                    'Timeline',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  if (liveJob.timeline.isEmpty)
                    Text(
                      'No timeline events recorded yet.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    )
                  else
                    ...liveJob.timeline.reversed.map(
                      (event) {
                        final isRejected = event.status == JobStatus.rejected;
                        final evidence = (event.evidenceQuote ?? '').trim();
                        final eventAccent = StatusPill.readableAccent(
                          event.status,
                          Theme.of(context).brightness,
                        );
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: GlassSurface(
                            borderRadius: 16,
                            tintColor: isRejected ? TracklyColors.rejected : eventAccent,
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: eventAccent.withValues(alpha: 0.16),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    event.status.icon,
                                    size: 16,
                                    color: eventAccent,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              event.status.label,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                color: eventAccent,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            dateFmt.format(event.date),
                                            textAlign: TextAlign.right,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                        ],
                                      ),
                                      if (event.note.isNotEmpty) ...[
                                        const SizedBox(height: 5),
                                        Text(
                                          event.note,
                                          style: const TextStyle(height: 1.35),
                                        ),
                                      ],
                                      if (evidence.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 8,
                                          ),
                                          decoration: BoxDecoration(
                                            color: (isRejected
                                                    ? TracklyColors.rejected
                                                    : eventAccent)
                                                .withValues(alpha: 0.10),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border(
                                              left: BorderSide(
                                                color: isRejected
                                                    ? TracklyColors.rejected
                                                    : eventAccent,
                                                width: 3,
                                              ),
                                            ),
                                          ),
                                          child: Text(
                                            isRejected
                                                ? 'Email line: "$evidence"'
                                                : 'Matched line: "$evidence"',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  fontStyle: FontStyle.italic,
                                                  height: 1.35,
                                                ),
                                          ),
                                        ),
                                      ],
                                      if (event.emailSubject != null &&
                                          event.emailSubject!.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          'Email: ${event.emailSubject}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  const SizedBox(height: 16),
                  Text(
                    'Personal Notes',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _notesController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText:
                          'Add recruiter name, salary range, interview prep notes...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TextButton.icon(
                        onPressed: () async {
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
                                  onPressed: () =>
                                      Navigator.of(ctx).pop(false),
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
                            if (context.mounted) Navigator.of(context).pop();
                          }
                        },
                        icon:
                            const Icon(Icons.delete_outline, color: TracklyColors.rejected),
                        label: const Text('Move to Bin',
                            style: TextStyle(color: TracklyColors.rejected)),
                      ),
                      if (hasOtherJobs)
                        OutlinedButton.icon(
                          onPressed: () => _showMergeDialog(liveJob),
                          icon: const Icon(Icons.merge_type_rounded, size: 18),
                          label: const Text('Merge'),
                        ),
                      FilledButton.icon(
                        onPressed: () async {
                          await widget.controller.updatePersonalNotes(
                            jobId: liveJob.id,
                            personalNotes: _notesController.text,
                          );
                          if (context.mounted) Navigator.of(context).pop();
                        },
                        icon: const Icon(Icons.save_rounded),
                        label: const Text('Save Notes'),
                      ),
                    ],
                  ),
                ],
              ),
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
      title: const Text('Edit Job Details'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _companyController,
              decoration: InputDecoration(
                labelText: 'Company',
                border: const OutlineInputBorder(),
                errorText: _errorText,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _roleController,
              decoration: const InputDecoration(
                labelText: 'Role / Position',
                border: OutlineInputBorder(),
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
                hintText: 'Filter jobs...',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: visible.isEmpty
                  ? const Center(child: Text('No matching jobs found.'))
                  : ListView.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, index) {
                        final candidate = visible[index];
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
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
