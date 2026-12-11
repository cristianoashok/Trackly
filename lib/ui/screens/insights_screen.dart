import 'dart:math' as math;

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

/// Insights (Nocturne): response gauge, KPI cards, funnel bars, a 10-day
/// mini timeline and the upcoming deadline rows.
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
            backgroundColor: Colors.black,
            extendBody: true,
            body: SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 144),
                    children: [
                      NocturneTitle(
                        'Insights',
                        subtitle:
                            '$total ${total == 1 ? 'application' : 'applications'} tracked',
                      ),
                      GlassEntrance(
                        index: 0,
                        child: _gaugeCard(context, responseRate),
                      ),
                      const SizedBox(height: 12),
                      GlassEntrance(
                        index: 1,
                        child: Row(
                          children: [
                            Expanded(child: _kpi('Tracked', total)),
                            const SizedBox(width: 10),
                            Expanded(
                                child: _kpi('Interview+', interviewPlusCount)),
                            const SizedBox(width: 10),
                            Expanded(child: _kpi('Priority', priorityCount)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      GlassEntrance(
                        index: 2,
                        child: _funnelCard(context, jobs),
                      ),
                      const SizedBox(height: 12),
                      GlassEntrance(
                        index: 3,
                        child: _nextTenDays(context, jobs),
                      ),
                      const SizedBox(height: 28),
                      NocturneHeading('Upcoming (${upcoming.length})'),
                      const SizedBox(height: 12),
                      if (upcoming.isEmpty)
                        const Text(
                          'No upcoming test deadlines or interview links detected yet.',
                          style: TextStyle(color: TracklyColors.text3),
                        )
                      else
                        ...upcoming.map(
                          (job) => _upcomingRow(context, job, dateFmt),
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

  Widget _card({required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: TracklyColors.surface1,
          borderRadius: BorderRadius.circular(TracklyTheme.tileRadius),
          border: Border.all(color: TracklyColors.line),
        ),
        child: child,
      );

  Widget _gaugeCard(BuildContext context, int rate) {
    return _card(
      child: Column(
        children: [
          Semantics(
            label: 'Response rate $rate percent',
            excludeSemantics: true,
            child: SizedBox(
              width: 240,
              height: 130,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: rate / 100),
                duration: TracklyMotion.d(
                    context, const Duration(milliseconds: 1400)),
                curve: TracklyTheme.smoothCurve,
                builder: (_, v, _) => CustomPaint(
                  painter: _GaugePainter(v),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Text(
                      '${(v * 100).round()}%',
                      style: const TextStyle(
                        fontFamily: TracklyTheme.fontDisplay,
                        fontSize: 56,
                        fontWeight: FontWeight.w700,
                        height: 1,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text('Response rate',
              style: TextStyle(color: TracklyColors.text2)),
        ],
      ),
    );
  }

  Widget _kpi(String label, int value) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CountUpText(
            value,
            id: 'insights_$label',
            style: const TextStyle(
              fontFamily: TracklyTheme.fontDisplay,
              fontSize: 28,
              fontWeight: FontWeight.w700,
              color: TracklyColors.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: TracklyColors.text2)),
        ],
      ),
    );
  }

  Widget _funnelCard(BuildContext context, List<JobApplication> jobs) {
    final counts = {
      for (final st in JobStatus.values)
        st: jobs.where((j) => j.status == st).length,
    };
    final maxCount = math.max(1, counts.values.fold<int>(0, math.max));
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const NocturneHeading('Funnel'),
          const SizedBox(height: 18),
          SizedBox(
            height: 190,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final st in JobStatus.values)
                  Expanded(
                    child: Semantics(
                      label: '${st.label}: ${counts[st]}',
                      excludeSemantics: true,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: Column(
                          children: [
                            // The bar area takes whatever height is left, so
                            // the count and label can never be pushed out.
                            Expanded(
                              child: LayoutBuilder(
                                builder: (context, c) {
                                  final barMax = math.max(0.0, c.maxHeight - 24);
                                  final target = math.max(
                                      4.0, barMax * counts[st]! / maxCount);
                                  return Column(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${counts[st]}',
                                        style: kMono.copyWith(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: statusColor(st),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Flexible(
                                        child: TweenAnimationBuilder<double>(
                                        tween: Tween<double>(begin: 0, end: target),
                                        duration: TracklyMotion.d(context,
                                            const Duration(milliseconds: 1100)),
                                        curve: TracklyTheme.springCurve,
                                        builder: (_, h, _) => Container(
                                          height: h.clamp(0.0, barMax),
                                          decoration: BoxDecoration(
                                            color: statusColor(st),
                                            borderRadius:
                                                const BorderRadius.vertical(
                                              top: Radius.circular(16),
                                              bottom: Radius.circular(4),
                                            ),
                                          ),
                                        ),
                                      ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 8),
                            // Whole word always visible: shrinks to fit.
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                st.label,
                                maxLines: 1,
                                style: const TextStyle(
                                    fontSize: 12, color: TracklyColors.text2),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _nextTenDays(BuildContext context, List<JobApplication> jobs) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = [for (var i = 0; i < 10; i++) today.add(Duration(days: i))];
    List<JobApplication> on(DateTime d) => jobs
        .where((j) =>
            j.nextDeadline != null &&
            j.status != JobStatus.rejected &&
            j.nextDeadline!.year == d.year &&
            j.nextDeadline!.month == d.month &&
            j.nextDeadline!.day == d.day)
        .toList();
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const NocturneHeading('Next 10 days'),
          const SizedBox(height: 18),
          SizedBox(
            child: Stack(
              children: [
                const Positioned(
                  left: 0,
                  right: 0,
                  top: 20,
                  child: Divider(height: 1, color: TracklyColors.line2),
                ),
                Row(
                  children: [
                    for (var i = 0; i < days.length; i++)
                      Expanded(
                        child: Semantics(
                          label:
                              '${DateFormat('EEEE MMM d').format(days[i])}: ${on(days[i]).length} deadlines',
                          excludeSemantics: true,
                          child: Column(
                            children: [
                              SizedBox(
                                height: 40,
                                child: Center(
                                  child: i == 0
                                      ? Container(
                                          width: 12,
                                          height: 12,
                                          decoration: const BoxDecoration(
                                            color: Colors.white,
                                            shape: BoxShape.circle,
                                          ),
                                        )
                                      : Wrap(
                                          direction: Axis.vertical,
                                          spacing: 3,
                                          children: [
                                            for (final j
                                                in on(days[i]).take(3))
                                              Container(
                                                width: 10,
                                                height: 10,
                                                decoration: BoxDecoration(
                                                  color: statusColor(j.status),
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                          ],
                                        ),
                                ),
                              ),
                              Text(
                                '${days[i].day}',
                                style: kMono.copyWith(
                                  color: i == 0
                                      ? Colors.white
                                      : TracklyColors.text3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (on(today).isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '${on(today).length} due today',
              style: const TextStyle(fontSize: 12, color: TracklyColors.text2),
            ),
          ],
        ],
      ),
    );
  }

  Widget _upcomingRow(
      BuildContext context, JobApplication job, DateFormat dateFmt) {
    final label = job.nextDeadlineLabel ??
        (job.status == JobStatus.test ? 'Assessment link' : 'Interview / call');
    final accent = statusColor(job.status);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassSurface(
        borderRadius: TracklyTheme.cardRadius,
        onTap: () {
          showFrostedModalSheet<void>(
            context: context,
            builder: (_) => JobDetailSheet(job: job, controller: controller),
          );
        },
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
                children: [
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
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                  if (job.nextDeadline != null)
                    Text(dateFmt.format(job.nextDeadline!), style: kMono),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (job.meetingUrl != null && job.meetingUrl!.isNotEmpty)
              NocturneButton(
                label: 'Open',
                height: 40,
                onPressed: () => _launchSafeUrl(job.meetingUrl!),
              )
            else
              StatusTag(job.status),
          ],
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  final double v;

  const _GaugePainter(this.v);

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 16.0;
    final r = math.min(size.width / 2, size.height) - stroke / 2;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height - 4),
      radius: r,
    );
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x12FFFFFF);
    canvas.drawArc(rect, math.pi, math.pi, false, track);
    if (v <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = Colors.white;
    canvas.drawArc(rect, math.pi, math.pi * v.clamp(0, 1), false, arc);
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) => old.v != v;
}
