import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/job_application.dart';
import '../../state/trackly_controller.dart';
import '../widgets/company_logo_avatar.dart';
import '../widgets/glass_surface.dart';
import '../widgets/job_detail_sheet.dart';
import '../widgets/status_pill.dart';
import '../theme/trackly_theme.dart';
import '../widgets/nocturne_widgets.dart';
import 'tab_nav.dart';

/// Displays application funnel & response rate stats plus upcoming
/// interview/assessment deadlines extracted from job emails.
class InsightsScreen extends StatelessWidget {
  final TracklyController controller;

  const InsightsScreen({super.key, required this.controller});

  Future<void> _launchSafeUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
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
              onSelect: (i) => goToTab(context, widget.controller, from: 1, to: i),
            ),
            appBar: const FrostedAppBar(
              title: Text('Stats & Deadlines'),
            ),
            body: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                  children: [
                    GlassEntrance(
                      index: 0,
                      child: _buildOverviewCard(
                        context,
                        total: total,
                        responseRate: responseRate,
                        interviewRate: interviewRate,
                        priorityCount: priorityCount,
                      ),
                    ),
                    const SizedBox(height: 16),
                    GlassEntrance(
                      index: 1,
                      child: _buildFunnelCard(context, jobs, total),
                    ),
                    const SizedBox(height: 16),
                    GlassEntrance(
                      index: 2,
                      child: GlassSurface(
                        borderRadius: 20,
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.event_available_rounded,
                                  size: 22,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Upcoming Deadlines & Calls (${upcoming.length})',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (upcoming.isEmpty)
                              Text(
                                'No upcoming test deadlines or interview links detected yet.',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                              )
                            else
                              ...upcoming.map((job) {
                                final label = job.nextDeadlineLabel ??
                                    (job.status == JobStatus.test
                                        ? 'Assessment link'
                                        : 'Interview / call');
                                final accent = StatusPill.readableAccent(
                                  job.status,
                                  Theme.of(context).brightness,
                                );
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: GlassSurface(
                                    borderRadius: 16,
                                    tintColor: accent,
                                    onTap: () {
                                      showFrostedModalSheet<void>(
                                        context: context,
                                        builder: (_) => JobDetailSheet(
                                          job: job,
                                          controller: controller,
                                        ),
                                      );
                                    },
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 11,
                                    ),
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
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${job.company} • $label',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                job.nextDeadline != null
                                                    ? '${job.role}\n${dateFmt.format(job.nextDeadline!)}'
                                                    : job.role,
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
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        if (job.meetingUrl != null &&
                                            job.meetingUrl!.isNotEmpty)
                                          FilledButton.tonal(
                                            onPressed: () =>
                                                _launchSafeUrl(job.meetingUrl!),
                                            child: const Text('Open'),
                                          )
                                        else
                                          StatusPill(status: job.status),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildOverviewCard(
    BuildContext context, {
    required int total,
    required int responseRate,
    required int interviewRate,
    required int priorityCount,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final items = [
      (
        label: 'Applications',
        value: '$total',
        accent: isDark ? TracklyColors.applied : TracklyColors.applied,
      ),
      (
        label: 'Response Rate',
        value: '$responseRate%',
        accent: isDark ? TracklyColors.test : TracklyColors.test,
      ),
      (
        label: 'Interview+ Rate',
        value: '$interviewRate%',
        accent: isDark ? TracklyColors.interview : TracklyColors.interview,
      ),
      (
        label: 'Priority Tracked',
        value: '$priorityCount',
        accent: isDark ? TracklyColors.offer : TracklyColors.offer,
      ),
    ];

    return GlassSurface(
      enableBlur: true,
      borderRadius: 20,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.insights_rounded,
                size: 22,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Text(
                'Response & Progress Stats',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 560 ? 4 : 2;
              const spacing = 10.0;
              final tileWidth =
                  (constraints.maxWidth - (spacing * (columns - 1))) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: items
                    .map(
                      (item) => SizedBox(
                        width: tileWidth,
                        child: _metricTile(
                          context,
                          item.label,
                          item.value,
                          item.accent,
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _metricTile(
    BuildContext context,
    String label,
    String value,
    Color accent,
  ) {
    return GlassSurface(
      borderRadius: 15,
      tintColor: accent,
      borderColor: accent.withValues(alpha: 0.28),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: accent,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildFunnelCard(
    BuildContext context,
    List<JobApplication> jobs,
    int total,
  ) {
    final brightness = Theme.of(context).brightness;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return GlassSurface(
      borderRadius: 20,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Application Funnel Breakdown',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 14),
          ...JobStatus.values.map((status) {
            final count = jobs.where((j) => j.status == status).length;
            final fraction = total > 0 ? count / total : 0.0;
            final pct = total > 0 ? ((count / total) * 100).round() : 0;
            final accent = StatusPill.readableAccent(status, brightness);

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(status.icon, size: 16, color: accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          status.label,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        '$count ($pct%)',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: fraction),
                    duration: disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 420),
                    curve: Curves.easeOutCubic,
                    builder: (_, val, _) => ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: val,
                        minHeight: 8,
                        color: accent,
                        backgroundColor: accent.withValues(alpha: 0.14),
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
