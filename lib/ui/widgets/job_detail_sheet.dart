import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/job_application.dart';
import '../../services/company_info_service.dart';
import '../../state/trackly_controller.dart';
import '../theme/trackly_theme.dart';
import 'company_logo_avatar.dart';
import 'nocturne_widgets.dart';
import 'quick_menu.dart';

/// Job detail (Nocturne): full-height sheet with one continuous scroll —
/// identity, status track, deadlines, then Company → Timeline → Notes — and a
/// floating glass footer. Controller calls are unchanged.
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
    _refreshCompany(result.company);
  }

  void _refreshCompany(String company) {
    if (company != _loadedCompanyName && mounted) {
      setState(() {
        _loadedCompanyName = company;
        _companyFuture = _companyService.fetchCompanyProfile(company);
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
    final confirmed = await confirmMoveToBin(context, liveJob);
    if (confirmed == true) {
      await widget.controller.deleteJob(liveJob.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _openMore(JobApplication liveJob) async {
    final ctrl = widget.controller;
    final action = await showQuickMenu(
      context,
      job: liveJob,
      canMerge: ctrl.data.jobs.length > 1,
      showDetails: false,
    );
    if (!mounted || action == null) return;
    if (action == 'edit') {
      await _showEditDialog(liveJob);
      return;
    }
    if (action == 'merge') {
      await _showMergeDialog(liveJob);
      return;
    }
    await runQuickAction(
      context,
      ctrl,
      liveJob,
      action,
      onDeleted: () {
        if (mounted) Navigator.of(context).pop();
      },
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

  // ------------------------------------------------------------ status track

  Widget _buildStatusTrack(JobApplication liveJob) {
    const steps = JobStatus.values;
    final current = steps.indexOf(liveJob.status);
    final curColor = statusColor(liveJob.status);
    return _card(
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 16),
      child: LayoutBuilder(
        builder: (context, c) {
          const node = 36.0;
          final gap = (c.maxWidth - node * steps.length) / (steps.length - 1);
          return Column(
            children: [
              SizedBox(
                height: node,
                child: Stack(
                  children: [
                    // Connector track + progress fill.
                    Positioned(
                      left: node / 2,
                      right: node / 2,
                      top: node / 2 - 1.5,
                      height: 3,
                      child: Container(color: TracklyColors.surface3),
                    ),
                    Positioned(
                      left: node / 2,
                      top: node / 2 - 1.5,
                      height: 3,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(end: current * (node + gap)),
                        duration: TracklyMotion.d(
                            context, const Duration(milliseconds: 1100)),
                        curve: TracklyTheme.smoothCurve,
                        builder: (_, w, _) =>
                            Container(width: w, color: curColor),
                      ),
                    ),
                    for (var i = 0; i < steps.length; i++)
                      Positioned(
                        left: i * (node + gap),
                        top: 0,
                        child: _trackNode(liveJob, steps[i], i <= current),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var i = 0; i < steps.length; i++)
                    Expanded(
                      child: Text(
                        steps[i].label,
                        textAlign: i == 0
                            ? TextAlign.left
                            : (i == steps.length - 1
                                ? TextAlign.right
                                : TextAlign.center),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight:
                              i == current ? FontWeight.w600 : FontWeight.w400,
                          color: i == current
                              ? statusColor(steps[i])
                              : TracklyColors.text3,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _trackNode(JobApplication liveJob, JobStatus s, bool done) {
    final color = statusColor(s);
    return NocturneTappable(
      semanticLabel: 'Set status to ${s.label}',
      selected: liveJob.status == s,
      onTap: () async {
        if (s == liveJob.status) return;
        await widget.controller.updateJobStatus(
          jobId: liveJob.id,
          newStatus: s,
        );
      },
      child: AnimatedContainer(
        duration: TracklyMotion.d(context, TracklyTheme.smoothDuration),
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: done ? color : Colors.black,
          shape: BoxShape.circle,
          border: Border.all(
            color: done ? color : TracklyColors.line2,
            width: 2,
          ),
        ),
        child: Icon(
          s.icon,
          size: 16,
          color: done ? Colors.black : TracklyColors.text3,
        ),
      ),
    );
  }

  // -------------------------------------------------------- deadlines/links

  Widget _buildLinksCard(JobApplication job, DateFormat dateFmt) {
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
      padding: const EdgeInsets.only(top: 12),
      child: _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (hasDeadline)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (job.nextDeadlineLabel ?? '').isNotEmpty
                              ? job.nextDeadlineLabel!
                              : 'Next deadline',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: TracklyColors.text,
                          ),
                        ),
                        if (job.nextDeadline != null)
                          Text(
                            dateFmt.format(job.nextDeadline!),
                            style: kMono,
                          ),
                      ],
                    ),
                  ),
                  if (job.nextDeadline != null)
                    Semantics(
                      label: countdownSemantics(job.nextDeadline!),
                      excludeSemantics: true,
                      child: Text(
                        formatCountdown(job.nextDeadline!),
                        style: kMono.copyWith(
                          fontSize: 30,
                          fontWeight: FontWeight.w600,
                          color: TracklyColors.text,
                        ),
                      ),
                    ),
                ],
              ),
            if (hasRecruiter)
              Padding(
                padding: EdgeInsets.only(top: hasDeadline ? 12 : 0),
                child: Row(
                  children: [
                    const Icon(Icons.person_outline_rounded,
                        size: 16, color: TracklyColors.text3),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        [
                          if ((job.recruiterName ?? '').isNotEmpty)
                            job.recruiterName!,
                          if ((job.recruiterEmail ?? '').isNotEmpty)
                            job.recruiterEmail!,
                        ].join(' • '),
                        style: const TextStyle(
                            fontSize: 13, color: TracklyColors.text),
                      ),
                    ),
                  ],
                ),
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
                    NocturneButton(
                      label: 'Open test / call',
                      icon: Icons.video_call_outlined,
                      height: 42,
                      onPressed: () => _openExternalLink(job.meetingUrl!),
                    ),
                  if ((job.recruiterEmail ?? '').isNotEmpty)
                    NocturneButton.glass(
                      label: 'Email recruiter',
                      icon: Icons.mail_outline_rounded,
                      height: 42,
                      onPressed: () =>
                          _openExternalLink('mailto:${job.recruiterEmail!}'),
                    ),
                  if (hasPortal)
                    NocturneButton.glass(
                      label: 'Open portal',
                      icon: Icons.open_in_new_rounded,
                      height: 42,
                      onPressed: () => _openExternalLink(job.portalUrl!),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- company

  Widget _buildCompany(String companyName) {
    return FutureBuilder<CompanyProfile?>(
      future: _companyFuture,
      builder: (context, snapshot) {
        final profile = snapshot.data;
        final isLoading = snapshot.connectionState == ConnectionState.waiting;
        if (isLoading) {
          return _card(
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(height: 12),
                SizedBox(height: 8),
                SkeletonBox(height: 12),
                SizedBox(height: 8),
                SkeletonBox(width: 180, height: 12),
                SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: SkeletonBox(height: 52, radius: 14)),
                    SizedBox(width: 8),
                    Expanded(child: SkeletonBox(height: 52, radius: 14)),
                    SizedBox(width: 8),
                    Expanded(child: SkeletonBox(height: 52, radius: 14)),
                  ],
                ),
              ],
            ),
          );
        }
        if (profile == null) {
          return _card(
            child: Text(
              'No public summary found for $companyName.',
              style: const TextStyle(color: TracklyColors.text3),
            ),
          );
        }
        final extras = <(String, String)>[
          if (profile.founded != null) ('Founded', profile.founded!),
          if (profile.employees != null) ('Size', '${profile.employees!} staff'),
          if (profile.sharePrice != null) ('Share price', profile.sharePrice!),
          if (profile.revenue != null) ('Revenue', profile.revenue!),
          if (profile.netIncome != null) ('Last profit', profile.netIncome!),
        ];
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ExpandableSummary(
                text: profile.simpleDescription,
                sourceUrl: profile.sourceUrl,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: _infoBox('Industry', profile.industry)),
                  const SizedBox(width: 8),
                  Expanded(child: _infoBox('HQ', profile.headquarters)),
                  const SizedBox(width: 8),
                  Expanded(child: _infoBox('Ticker', profile.ticker)),
                ],
              ),
              if (extras.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [for (final e in extras) _fact(e.$1, e.$2)],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _infoBox(String label, String? value) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: TracklyColors.surface2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: TracklyColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 11, color: TracklyColors.text3)),
          const SizedBox(height: 3),
          Text(
            (value ?? '').isEmpty ? '—' : value!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: TracklyColors.text,
            ),
          ),
        ],
      ),
    );
  }

  Widget _fact(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: TracklyColors.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: TracklyColors.line),
      ),
      child: Text.rich(
        TextSpan(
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

  // --------------------------------------------------------------- timeline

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
    final accent = statusColor(event.status);
    final evidence = (event.evidenceQuote ?? '').trim();
    final isRejected = event.status == JobStatus.rejected;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 32,
            child: Column(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: TracklyColors.tint(accent, 0.16),
                    shape: BoxShape.circle,
                    border: Border.all(color: accent),
                  ),
                  child: Icon(event.status.icon, size: 15, color: accent),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 1,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: TracklyColors.line2,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 20, top: 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          event.status.label,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(dateFmt.format(event.date),
                          style: kMono.copyWith(fontSize: 11)),
                    ],
                  ),
                  if (event.emailSubject != null &&
                      event.emailSubject!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      event.emailSubject!,
                      style: const TextStyle(
                          fontSize: 13, color: TracklyColors.text2),
                    ),
                  ],
                  if (event.note.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      event.note,
                      style: const TextStyle(
                          height: 1.4, color: TracklyColors.text2),
                    ),
                  ],
                  if (evidence.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: const Color(0xFF050507),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: TracklyColors.line),
                      ),
                      child: Text(
                        isRejected
                            ? 'Email line: "$evidence"'
                            : 'Matched line: "$evidence"',
                        style: kMono.copyWith(
                          height: 1.45,
                          color: TracklyColors.text2,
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
    );
  }

  // ------------------------------------------------------------------ build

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
        final mq = MediaQuery.of(context);
        final height = mq.size.height - mq.padding.top - 8;

        return SizedBox(
          height: height,
          child: ColoredBox(
            color: Colors.black,
            child: Padding(
              padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
              child: Stack(
                children: [
                  ListView(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 120),
                    children: [
                      Row(
                        children: [
                          NocturneIconButton(
                            icon: Icons.keyboard_arrow_down_rounded,
                            tooltip: 'Close details',
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                          const Spacer(),
                          NocturneIconButton(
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
                          const SizedBox(width: 10),
                          NocturneIconButton(
                            icon: Icons.edit_outlined,
                            tooltip: 'Edit company and role',
                            onPressed: () => _showEditDialog(liveJob),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: CompanyLogoAvatar(
                          company: liveJob.company,
                          domain: liveJob.companyDomain,
                          accentColor: statusColor(liveJob.status),
                          size: 76,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        liveJob.company,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: TracklyTheme.fontDisplay,
                          fontSize: 34,
                          fontWeight: FontWeight.w700,
                          height: 1.1,
                          letterSpacing: -1,
                          color: TracklyColors.text,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        liveJob.role,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 15, color: TracklyColors.text2),
                      ),
                      const SizedBox(height: 22),
                      _buildStatusTrack(liveJob),
                      _buildLinksCard(liveJob, dateFmt),
                      const SizedBox(height: 32),
                      const NocturneHeading('Company'),
                      const SizedBox(height: 12),
                      _buildCompany(liveJob.company),
                      const SizedBox(height: 32),
                      const NocturneHeading('Timeline'),
                      const SizedBox(height: 14),
                      _buildTimeline(liveJob, dateFmt),
                      const SizedBox(height: 32),
                      const NocturneHeading('Notes'),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _notesController,
                        minLines: 6,
                        maxLines: 6,
                        decoration: const InputDecoration(
                          labelText: 'Personal notes',
                          alignLabelWithHint: true,
                          hintText:
                              'Recruiter name, salary range, interview prep...',
                        ),
                      ),
                    ],
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12 + math.max(0.0, mq.padding.bottom - 8),
                    child: _footer(liveJob, hasOtherJobs),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _footer(JobApplication liveJob, bool hasOtherJobs) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: TracklyColors.glass,
        borderRadius: BorderRadius.circular(TracklyTheme.pillRadius),
        border: Border.all(color: TracklyColors.line2),
      ),
      child: Row(
        children: [
          NocturneIconButton(
            icon: Icons.delete_outline,
            tooltip: 'Move to Delete Bin',
            color: TracklyColors.rejected,
            fillColor: TracklyColors.tint(TracklyColors.rejected, 0.13),
            borderColor: TracklyColors.rejected.withValues(alpha: 0.4),
            onPressed: () => _confirmDelete(liveJob),
          ),
          if (hasOtherJobs) ...[
            const SizedBox(width: 8),
            NocturneIconButton(
              icon: Icons.merge_type_rounded,
              tooltip: 'Merge duplicate',
              onPressed: () => _showMergeDialog(liveJob),
            ),
          ],
          const SizedBox(width: 8),
          NocturneIconButton(
            icon: Icons.more_horiz_rounded,
            tooltip: 'More actions',
            onPressed: () => _openMore(liveJob),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: NocturneButton(
              label: 'Save notes',
              expand: true,
              height: 44,
              onPressed: () async {
                await widget.controller.updatePersonalNotes(
                  jobId: liveJob.id,
                  personalNotes: _notesController.text,
                );
                if (mounted) Navigator.of(context).pop();
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Company summary: shows four lines, with Show more / Show less, plus a
/// link to the source article when there is one.
class _ExpandableSummary extends StatefulWidget {
  final String text;
  final String? sourceUrl;

  const _ExpandableSummary({required this.text, this.sourceUrl});

  @override
  State<_ExpandableSummary> createState() => _ExpandableSummaryState();
}

class _ExpandableSummaryState extends State<_ExpandableSummary> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontSize: 13.5,
      height: 1.5,
      color: TracklyColors.text2,
    );
    return LayoutBuilder(
      builder: (context, c) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: 4,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: c.maxWidth);
        final long = painter.didExceedMaxLines;
        final url = (widget.sourceUrl ?? '').trim();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSize(
              duration: TracklyMotion.d(context, TracklyTheme.standardDuration),
              curve: TracklyTheme.smoothCurve,
              alignment: Alignment.topCenter,
              child: Text(
                widget.text,
                maxLines: _open ? null : 4,
                overflow: _open ? TextOverflow.visible : TextOverflow.ellipsis,
                style: style,
              ),
            ),
            if (long || url.startsWith('https'))
              Row(
                children: [
                  if (long)
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 36),
                      ),
                      onPressed: () => setState(() => _open = !_open),
                      child: Text(_open ? 'Show less' : 'Show more'),
                    ),
                  const Spacer(),
                  if (url.startsWith('https'))
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 36),
                      ),
                      onPressed: () => launchUrl(
                        Uri.parse(url),
                        mode: LaunchMode.externalApplication,
                      ),
                      child: const Text('Source'),
                    ),
                ],
              ),
          ],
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
                        final cNorm = _norm(candidate.company);
                        final likely = cNorm.isNotEmpty &&
                            (cNorm.contains(primaryNorm) ||
                                primaryNorm.contains(cNorm));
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
                          title: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  candidate.company,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                              if (likely) ...[
                                const SizedBox(width: 8),
                                const Text(
                                  'LIKELY',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: TracklyColors.success,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          subtitle: Text(
                            candidate.role,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: StatusTag(candidate.status),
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
