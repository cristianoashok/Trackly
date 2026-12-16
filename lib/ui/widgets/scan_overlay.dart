import 'dart:ui' show FontFeature;

import 'package:material_ui/material_ui.dart';

import '../theme/trackly_theme.dart';
import 'nocturne_widgets.dart';

/// Visual-only scan progress numbers (read from the controller's
/// ScanProgress by the caller).
class ScanVisual {
  final int checked;
  final int skipped;
  final int ignored;
  final int aiRead;
  final int added;
  final int updated;
  final String message;
  final String providerName;

  const ScanVisual({
    required this.checked,
    required this.skipped,
    required this.ignored,
    required this.aiRead,
    required this.added,
    required this.updated,
    required this.message,
    required this.providerName,
  });

  int get processed => skipped + ignored + aiRead;

  int get percent => checked <= 0
      ? 0
      : ((processed * 100) / checked).round().clamp(0, 99).toInt();

  String get phase => checked == 0
      ? 'Fetching emails'
      : (aiRead > 0 ? 'Reading with $providerName' : 'Scanning inbox');
}

/// The only scan UI: a small pill at the top of the Jobs screen.
///
/// While scanning it shows the phase, the percentage and a Stop button.
/// When the scan ends it turns into "Scan complete · X added · Y updated"
/// until it is tapped or times out (the caller removes it).
///
/// It has a fixed width and height, so changing text never resizes it or
/// moves anything around it, and it sits in its own repaint boundary so
/// progress updates repaint only the pill.
class ScanPill extends StatelessWidget {
  /// Set while scanning; null once the scan has finished.
  final ScanVisual? scanning;
  final bool stopping;
  final VoidCallback onStop;

  /// Set when the scan has finished: (added, updated).
  final (int, int)? finished;
  final VoidCallback onDismiss;

  const ScanPill({
    super.key,
    required this.scanning,
    required this.stopping,
    required this.onStop,
    required this.finished,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final width =
        (MediaQuery.sizeOf(context).width - 32).clamp(200.0, 360.0).toDouble();
    final v = scanning;
    final done = v == null && finished != null;

    return RepaintBoundary(
      child: Semantics(
        liveRegion: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(TracklyTheme.pillRadius),
            onTap: done ? onDismiss : null,
            child: Container(
              width: width,
              height: 48,
              padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
              decoration: BoxDecoration(
                color: TracklyColors.glass,
                borderRadius: BorderRadius.circular(TracklyTheme.pillRadius),
                border: Border.all(
                  color: done
                      ? TracklyColors.success.withValues(alpha: 0.5)
                      : TracklyColors.line2,
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: done
                        ? const Icon(Icons.check_circle_rounded,
                            size: 20, color: TracklyColors.success)
                        : const Spinner(
                            child: Icon(Icons.refresh_rounded,
                                size: 18, color: TracklyColors.success),
                          ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      done
                          ? 'Scan complete · ${finished!.$1} added · '
                              '${finished!.$2} updated'
                          : stopping
                              ? 'Stopping…'
                              : '${v!.phase} · ${v.percent}%',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: TracklyColors.text,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (done)
                    NocturneIconButton(
                      size: 36,
                      icon: Icons.close_rounded,
                      tooltip: 'Dismiss',
                      onPressed: onDismiss,
                    )
                  else
                    NocturneIconButton(
                      size: 36,
                      icon: Icons.stop_rounded,
                      tooltip: 'Stop scan',
                      color: TracklyColors.rejected,
                      loading: stopping,
                      onPressed: stopping ? null : onStop,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
