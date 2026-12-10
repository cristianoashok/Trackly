import 'dart:math' as math;
import 'dart:ui' show FontFeature, ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../theme/trackly_theme.dart';

/// Trackly app logomark: a white rounded square with a black "T" whose stem
/// ends in a tracked dot (see handoff spec section 2.1).
class TracklyLogoMark extends StatelessWidget {
  final double size;

  const TracklyLogoMark({super.key, this.size = 38});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Trackly',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: const CustomPaint(painter: _LogoPainter()),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 40, size.height / 40);
    final white = Paint()
      ..color = Colors.white
      ..isAntiAlias = true;
    final black = Paint()
      ..color = Colors.black
      ..isAntiAlias = true;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 40, 40),
        const Radius.circular(12),
      ),
      white,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(9, 10, 22, 6),
        const Radius.circular(3),
      ),
      black,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(17, 10, 6, 14),
        const Radius.circular(3),
      ),
      black,
    );
    canvas.drawCircle(const Offset(20, 30), 3, black);
  }

  @override
  bool shouldRepaint(covariant _LogoPainter oldDelegate) => false;
}

/// 44px round icon button: surface2 fill, 1px hairline, 20px icon.
class NocturneIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;
  final Color? borderColor;
  final bool loading;
  final double size;

  const NocturneIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
    this.borderColor,
    this.loading = false,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    final fg = color ?? TracklyColors.text;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: SizedBox(
          width: size,
          height: size,
          child: Material(
            color: TracklyColors.surface2,
            shape: CircleBorder(
              side: BorderSide(color: borderColor ?? TracklyColors.line),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: Center(
                child: loading
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: fg,
                        ),
                      )
                    : Icon(
                        icon,
                        size: 20,
                        color: onPressed == null
                            ? fg.withValues(alpha: 0.4)
                            : fg,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Filter pill: 40px high, surface1 fill and hairline when idle; when selected
/// the border takes the pill's colour and the fill is a 14% tint. No shadow.
class NocturnePill extends StatelessWidget {
  final String label;
  final int? count;
  final bool selected;
  final Color? color; // dot + selected colour; white when null
  final VoidCallback onTap;

  const NocturnePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? Colors.white;
    return Semantics(
      button: true,
      selected: selected,
      label: count == null ? label : '$label, $count',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: TracklyTheme.standardDuration,
          curve: TracklyTheme.smoothCurve,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          decoration: BoxDecoration(
            color: selected ? TracklyColors.tint(c, 0.14) : TracklyColors.surface1,
            borderRadius: BorderRadius.circular(TracklyTheme.pillRadius),
            border: Border.all(
              color: selected ? c : TracklyColors.line,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (color != null) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: selected ? TracklyColors.text : TracklyColors.text2,
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 8),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: selected ? c : TracklyColors.text3,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom dock with three tabs: Jobs, Insights, Settings.
/// Glass bar (rgba 8,8,10,.82, blur 20), hairline top border, no centre orb.
class NocturneDock extends StatelessWidget {
  final int current;
  final ValueChanged<int> onSelect;

  const NocturneDock({
    super.key,
    required this.current,
    required this.onSelect,
  });

  static const _tabs = <(IconData, String)>[
    (Icons.work_outline_rounded, 'Jobs'),
    (Icons.insights_rounded, 'Insights'),
    (Icons.settings_outlined, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: TracklyColors.glassBlur,
          sigmaY: TracklyColors.glassBlur,
        ),
        child: Container(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 8 + bottom),
          decoration: const BoxDecoration(
            color: TracklyColors.glass,
            border: Border(top: BorderSide(color: TracklyColors.line)),
          ),
          child: Row(
            children: [
              for (var i = 0; i < _tabs.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == current,
                    label: _tabs[i].$2,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelect(i),
                      child: SizedBox(
                        height: 52,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _tabs[i].$1,
                              size: 24,
                              color: i == current
                                  ? TracklyColors.text
                                  : TracklyColors.text3,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _tabs[i].$2,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: i == current
                                    ? TracklyColors.text
                                    : TracklyColors.text3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Scan progress card: a radar sweep, the live message and counts, and a stop
/// button. Tap the header to minimise it to a one-line pill. Visual only: all
/// values and callbacks come from the caller.
class ScanRadarCard extends StatefulWidget {
  final String message;
  final String details;
  final bool stopping;
  final VoidCallback? onStop;

  const ScanRadarCard({
    super.key,
    required this.message,
    required this.details,
    required this.stopping,
    required this.onStop,
  });

  @override
  State<ScanRadarCard> createState() => _ScanRadarCardState();
}

class _ScanRadarCardState extends State<ScanRadarCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  bool _minimized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _spin.stop();
    } else if (!_spin.isAnimating) {
      _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radar = SizedBox(
      width: _minimized ? 22 : 64,
      height: _minimized ? 22 : 64,
      child: AnimatedBuilder(
        animation: _spin,
        builder: (_, _) =>
            CustomPaint(painter: _RadarPainter(_spin.value)),
      ),
    );

    if (_minimized) {
      return Semantics(
        button: true,
        label: 'Scan in progress, tap to expand',
        child: GestureDetector(
          onTap: () => setState(() => _minimized = false),
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: TracklyColors.surface1,
              borderRadius: BorderRadius.circular(TracklyTheme.pillRadius),
              border: Border.all(color: TracklyColors.line2),
            ),
            child: Row(
              children: [
                radar,
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.message,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: TracklyColors.text,
                    ),
                  ),
                ),
                const Icon(Icons.expand_more_rounded,
                    size: 20, color: TracklyColors.text3),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: TracklyColors.surface1,
        borderRadius: BorderRadius.circular(TracklyTheme.cardRadius),
        border: Border.all(color: TracklyColors.line),
      ),
      child: Row(
        children: [
          radar,
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: TracklyColors.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.details,
                  style: const TextStyle(
                    fontFamily: TracklyTheme.fontMono,
                    fontSize: 11,
                    height: 1.4,
                    color: TracklyColors.text3,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    GestureDetector(
                      onTap: widget.stopping ? null : widget.onStop,
                      child: Container(
                        height: 32,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius:
                              BorderRadius.circular(TracklyTheme.pillRadius),
                          border: Border.all(
                            color: TracklyColors.rejected
                                .withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          widget.stopping ? 'Stopping...' : 'Stop',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: TracklyColors.rejected,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: () => setState(() => _minimized = true),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          'Minimise',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: TracklyColors.text2,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  final double t;

  const _RadarPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = TracklyColors.line2;
    canvas.drawCircle(c, r - 0.5, ring);
    canvas.drawCircle(c, r * 0.62, ring);
    canvas.drawCircle(c, r * 0.24, ring);

    final angle = t * 2 * math.pi;
    // Fading trail behind the sweep line.
    for (var i = 0; i < 12; i++) {
      final a = angle - i * 0.07;
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..color = TracklyColors.offer.withValues(alpha: 0.5 * (1 - i / 12));
      canvas.drawLine(
        c,
        c + Offset(math.cos(a), math.sin(a)) * (r - 1),
        p,
      );
    }
    canvas.drawCircle(c, 2, Paint()..color = TracklyColors.offer);
  }

  @override
  bool shouldRepaint(covariant _RadarPainter old) => old.t != t;
}
