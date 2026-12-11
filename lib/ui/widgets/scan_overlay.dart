import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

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
      ? 'Fetching new emails'
      : (aiRead > 0 ? 'Reading with $providerName' : 'Scanning inbox');
}

/// Full-screen radar shown while a scan runs.
class ScanRadarScreen extends StatelessWidget {
  final ScanVisual v;
  final bool stopping;
  final VoidCallback onStop;
  final VoidCallback onMinimise;

  const ScanRadarScreen({
    super.key,
    required this.v,
    required this.stopping,
    required this.onStop,
    required this.onMinimise,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Scanning inbox',
                          style: TextStyle(
                            fontFamily: TracklyTheme.fontDisplay,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: TracklyColors.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          v.phase,
                          style: const TextStyle(
                              fontSize: 13, color: TracklyColors.text2),
                        ),
                      ],
                    ),
                  ),
                  NocturneIconButton(
                    icon: Icons.close_fullscreen_rounded,
                    tooltip: 'Minimise scan',
                    onPressed: onMinimise,
                  ),
                ],
              ),
              Expanded(
                child: Center(
                  child: FittedBox(
                    child: Semantics(
                      label: 'Scan ${v.percent} percent complete',
                      child: _Radar(percent: v.percent, blips: v.processed ~/ 4),
                    ),
                  ),
                ),
              ),
              // Fixed two-line height: the message alternates between one and
              // two lines, and a changing height made the radar resize and
              // jump (flicker).
              SizedBox(
                height: 38,
                child: Center(
                  child: Text(
                    v.message,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13, height: 1.35, color: TracklyColors.text2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _stat('Checked', v.checked),
                  const SizedBox(width: 10),
                  _stat('Skipped', v.skipped),
                  const SizedBox(width: 10),
                  _stat('AI read', v.aiRead),
                ],
              ),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: v.percent / 100),
                  duration: TracklyMotion.d(
                      context, TracklyTheme.smoothDuration),
                  builder: (_, val, _) => LinearProgressIndicator(
                    value: val,
                    minHeight: 6,
                    color: Colors.white,
                    backgroundColor: TracklyColors.surface3,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              NocturneButton.danger(
                label: stopping ? 'Stopping...' : 'Stop and save progress',
                icon: Icons.stop_rounded,
                expand: true,
                loading: stopping,
                onPressed: stopping ? null : onStop,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(String label, int value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          color: const Color(0x0AFFFFFF),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: TracklyColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$value',
              style: kMono.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: TracklyColors.text,
              ),
            ),
            const SizedBox(height: 2),
            Text(label,
                style: const TextStyle(fontSize: 12, color: TracklyColors.text2)),
          ],
        ),
      ),
    );
  }
}

class _Radar extends StatefulWidget {
  final int percent;
  final int blips;

  const _Radar({required this.percent, required this.blips});

  @override
  State<_Radar> createState() => _RadarState();
}

class _RadarState extends State<_Radar> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    TracklyMotion.off(context) ? _c.stop() : _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 272,
      height: 272,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _c,
            builder: (_, _) => CustomPaint(
              size: const Size(272, 272),
              painter: _RadarPainter(
                _c.value,
                math.min(widget.blips, 48),
                animate: !TracklyMotion.off(context),
              ),
            ),
          ),
          Text(
            '${widget.percent}%',
            style: const TextStyle(
              fontFamily: TracklyTheme.fontDisplay,
              fontSize: 54,
              fontWeight: FontWeight.w700,
              color: TracklyColors.text,
            ),
          ),
        ],
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  final double t;
  final int blips;
  final bool animate;

  const _RadarPainter(this.t, this.blips, {required this.animate});

  static const _colors = [
    TracklyColors.applied,
    TracklyColors.test,
    TracklyColors.interview,
    TracklyColors.offer,
    TracklyColors.rejected,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    const ringColor = Color(0x382BFFA8);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = ringColor;
    for (final f in [1.0, 0.68, 0.36]) {
      canvas.drawCircle(c, r * f - 1, ring);
    }
    if (animate) {
      // Two expanding pulse rings.
      for (final offset in [0.0, 0.5]) {
        final p = (t + offset) % 1.0;
        canvas.drawCircle(
          c,
          r * p,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = TracklyColors.success.withValues(alpha: 0.35 * (1 - p)),
        );
      }
      // Sweep wedge (flat fill) + leading edge.
      final a = t * 2 * math.pi - math.pi / 2;
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r - 1),
        a - 0.6,
        0.6,
        true,
        Paint()..color = TracklyColors.success.withValues(alpha: 0.12),
      );
      canvas.drawLine(
        c,
        c + Offset(math.cos(a), math.sin(a)) * (r - 1),
        Paint()
          ..strokeWidth = 1.5
          ..color = TracklyColors.success.withValues(alpha: 0.7),
      );
    }
    // Blips: deterministic positions, rotating status colours.
    final rnd = math.Random(7);
    for (var i = 0; i < blips; i++) {
      final ang = rnd.nextDouble() * 2 * math.pi;
      final dist = r * (0.42 + rnd.nextDouble() * 0.5);
      canvas.drawCircle(
        c + Offset(math.cos(ang), math.sin(ang)) * dist,
        4.5,
        Paint()..color = _colors[i % _colors.length],
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter old) =>
      old.t != t || old.blips != blips;
}

/// Minimised scan: glass pill at the top centre.
class ScanMiniPill extends StatelessWidget {
  final int percent;
  final bool stopping;
  final VoidCallback onExpand;
  final VoidCallback onStop;

  const ScanMiniPill({
    super.key,
    required this.percent,
    required this.stopping,
    required this.onExpand,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(TracklyTheme.pillRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: TracklyColors.glassBlur,
            sigmaY: TracklyColors.glassBlur,
          ),
          child: Container(
            height: 48,
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            decoration: BoxDecoration(
              color: TracklyColors.glass,
              borderRadius: BorderRadius.circular(TracklyTheme.pillRadius),
              border: Border.all(color: TracklyColors.line2),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Spinner(
                  child: Icon(Icons.refresh_rounded,
                      size: 18, color: TracklyColors.success),
                ),
                const SizedBox(width: 10),
                Text(
                  'Scanning $percent%',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: TracklyColors.text,
                  ),
                ),
                const SizedBox(width: 12),
                NocturneIconButton(
                  size: 36,
                  icon: Icons.open_in_full_rounded,
                  tooltip: 'Open scan progress',
                  onPressed: onExpand,
                ),
                const SizedBox(width: 6),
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
    );
  }
}

/// Scan finished: white check circle + one-off confetti burst + summary.
class ScanFinishScreen extends StatefulWidget {
  final int added;
  final int updated;
  final String? detail;
  final VoidCallback onDone;

  const ScanFinishScreen({
    super.key,
    required this.added,
    required this.updated,
    required this.onDone,
    this.detail,
  });

  @override
  State<ScanFinishScreen> createState() => _ScanFinishScreenState();
}

class _ScanFinishScreenState extends State<ScanFinishScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TracklyMotion.off(context)) {
      _c.value = 1;
    } else if (!_c.isAnimating && _c.value == 0) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black,
      child: InkWell(
        onTap: widget.onDone,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, _) => CustomPaint(
                    painter: _ConfettiPainter(
                        TracklyMotion.off(context) ? 1 : _c.value),
                  ),
                ),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ScaleTransition(
                  scale: CurvedAnimation(
                    parent: _c,
                    curve: const Interval(0, 0.4,
                        curve: TracklyTheme.springCurve),
                  ),
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.check_rounded,
                        size: 44, color: Colors.black),
                  ),
                ),
                const SizedBox(height: 22),
                const Text(
                  'Scan complete',
                  style: TextStyle(
                    fontFamily: TracklyTheme.fontDisplay,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: TracklyColors.text,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${widget.added} added · ${widget.updated} updated',
                  style: kMono.copyWith(fontSize: 14, color: TracklyColors.text2),
                ),
                if ((widget.detail ?? '').isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    child: Text(
                      widget.detail!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.45,
                        color: TracklyColors.text3,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 26),
                NocturneButton(label: 'Done', onPressed: widget.onDone),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final double t;

  const _ConfettiPainter(this.t);

  static const _colors = [
    TracklyColors.applied,
    TracklyColors.test,
    TracklyColors.interview,
    TracklyColors.offer,
    TracklyColors.rejected,
    Colors.white,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (t >= 1) return;
    final rnd = math.Random(11);
    final c = Offset(size.width / 2, size.height / 2 - 60);
    for (var i = 0; i < 70; i++) {
      final ang = rnd.nextDouble() * 2 * math.pi;
      final speed = 180 + rnd.nextDouble() * 260;
      final pos = c +
          Offset(math.cos(ang), math.sin(ang)) * speed * t +
          Offset(0, 420 * t * t);
      final paint = Paint()
        ..color = _colors[i % _colors.length].withValues(alpha: 1 - t);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(ang + t * 8);
      canvas.drawRect(const Rect.fromLTWH(-3, -1.5, 6, 3), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter old) => old.t != t;
}
