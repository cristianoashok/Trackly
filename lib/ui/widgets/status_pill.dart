import 'package:material_ui/material_ui.dart';
import '../../models/job_application.dart';

/// Color-coded faded-glossy status pill displayed right next to each job.
class StatusPill extends StatelessWidget {
  final JobStatus status;
  final bool compact;

  const StatusPill({
    super.key,
    required this.status,
    this.compact = false,
  });

  static Color readableAccent(JobStatus status, Brightness brightness) {
    if (brightness == Brightness.light) return status.color;
    switch (status) {
      case JobStatus.applied:
        return const Color(0xFF60A5FA);
      case JobStatus.test:
        return const Color(0xFFFBBF24);
      case JobStatus.interview:
        return const Color(0xFFC084FC);
      case JobStatus.offer:
        return const Color(0xFF4ADE80);
      case JobStatus.rejected:
        return const Color(0xFFF87171);
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final accent = readableAccent(status, brightness);
    final isDark = brightness == Brightness.dark;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: isDark ? 0.22 : 0.14),
            accent.withValues(alpha: isDark ? 0.10 : 0.06),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.38 : 0.28),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            status.icon,
            size: compact ? 13 : 14.5,
            color: accent,
          ),
          const SizedBox(width: 5),
          Text(
            status.label,
            style: TextStyle(
              color: accent,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.1,
              fontSize: compact ? 11.5 : 12.5,
            ),
          ),
        ],
      ),
    );
  }
}
