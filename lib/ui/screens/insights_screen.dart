import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/job_application.dart';
import '../../state/trackly_controller.dart';
import '../widgets/company_logo_avatar.dart';
import '../widgets/job_detail_sheet.dart';
import '../widgets/status_pill.dart';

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

        return Scaffold(
          appBar: AppBar(
            title: const Text('Stats & Deadlines'),
          ),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _buildOverviewCard(
                    context,
                    total: total,
                    responseRate: responseRate,
                    interviewRate: interviewRate,
                    priorityCount: priorityCount,
                  ),
                  const SizedBox(height: 16),
                  _buildFunnelCard(context, jobs, total),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.event_available_rounded, size: 24),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Upcoming Deadlines & Calls (${upcoming.length})',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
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
                              return Card(
                                elevation: 0,
                                margin: const EdgeInsets.only(bottom: 8),
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest
                                    .withValues(alpha: 0.4),
                                child: ListTile(
                                  leading: CompanyLogoAvatar(
                                    company: job.company,
                                    domain: job.companyDomain,
                                    accentColor: job.status.color,
                                    size: 40,
                                  ),
                                  title: Text(
                                    '${job.company} • $label',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    job.nextDeadline != null
                                        ? '${job.role}\n${dateFmt.format(job.nextDeadline!)}'
                                        : job.role,
                                  ),
                                  isThreeLine: job.nextDeadline != null,
                                  trailing: job.meetingUrl != null &&
                                          job.meetingUrl!.isNotEmpty
                                      ? FilledButton.tonal(
                                          onPressed: () =>
                                              _launchSafeUrl(job.meetingUrl!),
                                          child: const Text('Open'),
                                        )
                                      : StatusPill(status: job.status),
                                  onTap: () {
                                    showModalBottomSheet<void>(
                                      context: context,
                                      isScrollControlled: true,
                                      useSafeArea: true,
                                      builder: (_) => JobDetailSheet(
                                        job: job,
                                        controller: controller,
                                      ),
                                    );
                                  },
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.insights_rounded, size: 26),
                const SizedBox(width: 10),
                Text(
                  'Response & Progress Stats',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _metricTile(context, 'Applications', '$total', Colors.blue),
                _metricTile(
                    context, 'Response Rate', '$responseRate%', Colors.amber.shade800),
                _metricTile(
                    context, 'Interview+ Rate', '$interviewRate%', Colors.purple),
                _metricTile(
                    context, 'Priority Tracked', '$priorityCount', Colors.teal),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _metricTile(
    BuildContext context,
    String label,
    String value,
    Color accent,
  ) {
    return Container(
      width: 145,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: accent,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Application Funnel Breakdown',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            ...JobStatus.values.map((status) {
              final count = jobs.where((j) => j.status == status).length;
              final fraction = total > 0 ? count / total : 0.0;
              final pct = total > 0 ? ((count / total) * 100).round() : 0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(status.icon, size: 16, color: status.color),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            status.label,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text('$count ($pct%)'),
                      ],
                    ),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(
                      value: fraction,
                      minHeight: 7,
                      borderRadius: BorderRadius.circular(6),
                      color: status.color,
                      backgroundColor: status.color.withValues(alpha: 0.14),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
