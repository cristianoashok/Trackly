import 'package:material_ui/material_ui.dart';

import '../../models/job_application.dart';
import '../theme/trackly_theme.dart';

/// Design 2 status tag: an 8px flat dot plus the status name in the status
/// colour. No pill chrome, no gradient, no glow. (Class name kept so existing
/// screens keep compiling.)
class StatusPill extends StatelessWidget {
  final JobStatus status;
  final bool compact;

  const StatusPill({
    super.key,
    required this.status,
    this.compact = false,
  });

  /// Nocturne status colours. Light mode keeps the model's own colours.
  static Color readableAccent(JobStatus status, Brightness brightness) {
    if (brightness == Brightness.light) return status.color;
    switch (status) {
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
    final accent = readableAccent(status, Theme.of(context).brightness);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          status.label,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            color: accent,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
            fontSize: compact ? 12 : 13,
          ),
        ),
      ],
    );
  }
}
