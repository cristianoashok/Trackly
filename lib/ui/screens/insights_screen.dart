import 'dart:ui' show FontFeature;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/job_application.dart';
import '../../state/trackly_controller.dart';
import '../theme/trackly_theme.dart';
import '../widgets/company_logo_avatar.dart';
import '../widgets/glass_surface.dart';
import '../widgets/job_detail_sheet.dart';
import '../widgets/nocturne_widgets.dart';
import '../widgets/status_pill.dart';
import 'tab_nav.dart';

/// Insights (Nocturne): big mono numbers, flat status bars, deadline rows.
class InsightsScreen extends StatelessWidget {
  final TracklyController controller;

  const InsightsScreen({super.key, required this.controller});

  Future<void> _launchSafeUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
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

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final jobs = controller.data.jobs;
        final total = jobs.length;
        final respondedCount =
            jobs.where((j) => j.status != JobStatus.applied).length;
        final interviewPlusCount = jobs
            .where((j) =>
                j.status == JobStatus.interview || j.status == JobStatus.offer)
            .length;
        final priorityCount = jobs.where((j) => j.isPriority).length;

        final responseRate =
            total > 0 ? ((respondedCount / total) * 100).round() : 0;
        final interviewRate =
            total > 0 ? ((interviewPlusCount / total) * 100).round() : 0;

        final upcoming = jobs
            .where((j) =>
                j.status != JobStatus.rejected &&
                (j.nextDeadline != null ||
                    (j.meetingUrl != null && j.meetingUrl!.isNotEmpty)))
            .toList()
          ..sort((a, b) {
            final da = a.nextDeadline ?? a.lastUpdated;
            final db = b.nextDeadline ?? b.lastUpdated;
            return da.compareTo(db);
          });

        final dateFmt = DateFormat('MMM d, yyyy • h:mm a');

        return TracklyBackdrop(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            bottomNavigationBar: NocturneDock(
              current: 1,
              onSelect: (i) => goToTab(context, controller, from: 1, to: i),
            ),
            body: SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                    children: [
                      const Text(
                        'Insights',
                        style: TextStyle(
                          fontFamily: TracklyTheme.fontDisplay,
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.8,
                          color: TracklyColors.text,
                        ),
                      ),
                      const SizedBox(height: 18),
                      GlassEntrance(
                        index: 0,
                        child: _buildOverview(
                          total: total,
                          responseRate: responseRate,
                          interviewRate: interviewRate,
                          priorityCount: priorityCount,
                        ),
                      ),
                      const SizedBox(height: 14),
                      GlassEntrance(
                        index: 1,
                        child: _buildFunnel(context, jobs, total),
                      ),
                      const SizedBox(height: 14),
                      GlassEntrance(
                        index: 2,
                        child: GlassSurface(
                          borderRadius: TracklyTheme.cardRadius,
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Upcoming (${upcoming.length})',
                                style: const TextStyle(
                                  fontFamily: TracklyTheme.fontDisplay,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  color: TracklyColors.text,
                                ),
                              ),
                              const SizedBox(height: 12),
                              if (upcoming.isEmpty)
                                const Text(
                                  'No upcoming test deadlines or interview links detected yet.',
                                  style: TextStyle(color: TracklyColors.text3),
                                )
                              else
                                ...upcoming.map(
                                  (job) =>
                                      _upcomingRow(context, job, dateFmt),
                                ),
                            ],
                          ),
                        ),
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

  Widget _upcomingRow(
      BuildContext context, JobApplication job, DateFormat dateFmt) {
    final label = job.nextDeadlineLabel ??
        (job.status == JobStatus.test ? 'Assessment link' : 'Interview / call');
    final accent = _statusColor(job.status);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassSurface(
        borderRadius: 18,
        onTap: () {
          showFrostedModalSheet<void>(
            context: context,
            builder: (_) => JobDetailSheet(job: job, controller: controller),
          );
        },
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            CompanyLogoAvatar(
              company: job.company,
              domain: job.companyDomain,
              accentColor: accent,
              size: 42,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${job.company} • $label',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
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
                      fontSize: 12.5,
                      color: TracklyColors.text2,
                    ),
                  ),
                  if (job.nextDeadline != null)
                    Text(
                      dateFmt.format(job.nextDeadline!),
                      style: const TextStyle(
                        fontFamily: TracklyTheme.fontMono,
                        fontSize: 11,
                        color: TracklyColors.text3,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (job.meetingUrl != null && job.meetingUrl!.isNotEmpty)
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                onPressed: () => _launchSafeUrl(job.meetingUrl!),
                child: const Text('Open'),
              )
            else
              StatusPill(status: job.status),
          ],
        ),
      ),
    );
  }

  Widget _buildOverview({
    required int total,
    required int responseRate,
    required int interviewRate,
    required int priorityCount,
  }) {
    final items = [
      (label: 'Applications', value: '$total', accent: TracklyColors.applied),
      (
        label: 'Response rate',
        value: '$responseRate%',
        accent: TracklyColors.test
      ),
      (
        label: 'Interview+ rate',
        value: '$interviewRate%',
        accent: TracklyColors.interview
      ),
      (
        label: 'Priority',
        value: '$priorityCount',
        accent: TracklyColors.offer
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 560 ? 4 : 2;
        const spacing = 10.0;
        final tileWidth =
            (constraints.maxWidth - (spacing * (columns - 1))) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final item in items)
              SizedBox(
                width: tileWidth,
                child: GlassSurface(
                  borderRadius: TracklyTheme.cardRadius,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.value,
                        style: const TextStyle(
                          fontFamily: TracklyTheme.fontMono,
                          fontSize: 28,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -1,
                          color: TracklyColors.text,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: item.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              item.label,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: TracklyColors.text2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildFunnel(
    BuildContext context,
    List<JobApplication> jobs,
    int total,
  ) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return GlassSurface(
      borderRadius: TracklyTheme.cardRadius,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Funnel',
            style: TextStyle(
              fontFamily: TracklyTheme.fontDisplay,
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: TracklyColors.text,
            ),
          ),
          const SizedBox(height: 16),
          ...JobStatus.values.map((status) {
            final count = jobs.where((j) => j.status == status).length;
            final fraction = total > 0 ? count / total : 0.0;
            final pct = total > 0 ? ((count / total) * 100).round() : 0;
            final accent = _statusColor(status);

            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration:
                            BoxDecoration(color: accent, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          status.label,
                          style: const TextStyle(
                            fontWeight: FontWeight.w500,
                            color: TracklyColors.text,
                          ),
                        ),
                      ),
                      Text(
                        '$count · $pct%',
                        style: const TextStyle(
                          fontFamily: TracklyTheme.fontMono,
                          fontSize: 12,
                          color: TracklyColors.text3,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: fraction),
                    duration: disableAnimations
                        ? Duration.zero
                        : TracklyTheme.smoothDuration,
                    curve: TracklyTheme.smoothCurve,
                    builder: (_, val, _) => ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: val,
                        minHeight: 6,
                        color: accent,
                        backgroundColor: TracklyColors.surface3,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
