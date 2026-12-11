import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature, ImageFilter, PathMetric;

import 'package:material_ui/material_ui.dart';

import '../../models/job_application.dart';
import '../theme/trackly_theme.dart';

// ============================================================== motion / util

/// In-app "Calm" mode. When on, main.dart reports reduced motion to the whole
/// app, so every animation that checks `MediaQuery.disableAnimationsOf` stops.
class TracklyMotion {
  TracklyMotion._();
  static final ValueNotifier<bool> calm = ValueNotifier<bool>(false);

  static bool off(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  static Duration d(BuildContext context, Duration full) =>
      off(context) ? Duration.zero : full;
}

/// Session-wide UI preferences set from Settings.
class TracklyPrefs {
  TracklyPrefs._();
  /// Jobs screen layout: false = list, true = board.
  static final ValueNotifier<bool> boardView = ValueNotifier<bool>(false);

  /// Selected dock tab: 0 Jobs, 1 Insights, 2 Settings.
  static final ValueNotifier<int> tab = ValueNotifier<int>(0);

  /// Hides the dock while a full-screen flow (onboarding, scan) is showing.
  static final ValueNotifier<bool> dockHidden = ValueNotifier<bool>(false);
}

Color statusColor(JobStatus s) {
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

/// Compact countdown text such as "4d 15h", "3h 20m", "12m" or "now".
String formatCountdown(DateTime when) {
  final diff = when.difference(DateTime.now());
  if (diff.isNegative) return 'now';
  if (diff.inDays >= 1) return '${diff.inDays}d ${diff.inHours % 24}h';
  if (diff.inHours >= 1) return '${diff.inHours}h ${diff.inMinutes % 60}m';
  return '${math.max(1, diff.inMinutes)}m';
}

/// Spoken form of a countdown, e.g. "4 days 15 hours left".
String countdownSemantics(DateTime when) {
  final diff = when.difference(DateTime.now());
  if (diff.isNegative) return 'Starting now';
  String p(int n, String w) => '$n $w${n == 1 ? '' : 's'}';
  if (diff.inDays >= 1) {
    return '${p(diff.inDays, 'day')} ${p(diff.inHours % 24, 'hour')} left';
  }
  if (diff.inHours >= 1) {
    return '${p(diff.inHours, 'hour')} ${p(diff.inMinutes % 60, 'minute')} left';
  }
  return '${p(math.max(1, diff.inMinutes), 'minute')} left';
}

const TextStyle kMono = TextStyle(
  fontFamily: TracklyTheme.fontMono,
  fontSize: 12,
  color: TracklyColors.text3,
  fontFeatures: [FontFeature.tabularFigures()],
);

// ============================================================ tappable base

/// Tap target with spring press-scale, keyboard activation (Enter/Space) and a
/// 2px white focus ring that only shows for keyboard focus.
class NocturneTappable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius borderRadius;
  final double pressedScale;
  final String? semanticLabel;
  final bool selected;

  const NocturneTappable({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.pressedScale = 0.96,
    this.semanticLabel,
    this.selected = false,
  });

  @override
  State<NocturneTappable> createState() => _NocturneTappableState();
}

class _NocturneTappableState extends State<NocturneTappable> {
  bool _pressed = false;
  bool _focused = false;

  void _set(bool v) {
    if (widget.onTap == null && widget.onLongPress == null) return;
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return Semantics(
      button: true,
      enabled: enabled,
      selected: widget.selected,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        enabled: enabled,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          onTapDown: (_) => _set(true),
          onTapUp: (_) => _set(false),
          onTapCancel: () => _set(false),
          child: AnimatedScale(
            scale: _pressed ? widget.pressedScale : 1,
            duration: TracklyMotion.d(
                context, const Duration(milliseconds: 350)),
            curve: TracklyTheme.springCurve,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: widget.borderRadius,
                border: _focused
                    ? Border.all(color: Colors.white, width: 2)
                    : null,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

// ================================================================== brand

/// Trackly logomark ("Keycap Cut"): a bold serif Z on a rounded key with a
/// solid edge behind it, split by one cut from top right to bottom left.
/// Drawn white on the app's black background.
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

  // Z outline in the mark's 200-unit design space (see assets/brand).
  static const List<Offset> _z = [
    Offset(24, 20), Offset(78, 20), Offset(78, 30), Offset(42, 72),
    Offset(70, 72), Offset(72, 62), Offset(80, 62), Offset(80, 82),
    Offset(22, 82), Offset(22, 72), Offset(58, 30), Offset(32, 30),
    Offset(30, 40), Offset(22, 40),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // The mark spans roughly 23..175 of its 200-unit box; fit that span.
    final s = size.shortestSide / 152;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(s, s);
    canvas.translate(-23, -23);

    final white = Paint()..color = Colors.white;
    final bg = Paint()..color = TracklyColors.bg;

    // Solid edge behind the key.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(40, 40, 130, 130), const Radius.circular(30)),
      white,
    );
    // Key face with a white outline.
    final face = RRect.fromRectAndRadius(
        const Rect.fromLTWH(28, 28, 130, 130), const Radius.circular(30));
    canvas.drawRRect(face, bg);
    canvas.drawRRect(
      face,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9,
    );
    // The Z.
    final z = Path()
      ..addPolygon(
        [for (final p in _z) Offset(42 + p.dx * 1.02, 42 + p.dy * 1.02)],
        true,
      );
    canvas.drawPath(z, white);
    canvas.drawPath(
      z,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round,
    );
    // The cut.
    canvas.drawLine(
      const Offset(186, 14),
      const Offset(14, 186),
      bg
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LogoPainter oldDelegate) => false;
}

/// Logomark with flat status-coloured dots orbiting it (onboarding).
class OrbitingLogo extends StatefulWidget {
  final double size;

  const OrbitingLogo({super.key, this.size = 88});

  @override
  State<OrbitingLogo> createState() => _OrbitingLogoState();
}

class _OrbitingLogoState extends State<OrbitingLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 14));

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
    final box = widget.size * 2.3;
    const colors = [
      TracklyColors.applied,
      TracklyColors.test,
      TracklyColors.interview,
      TracklyColors.offer,
      TracklyColors.rejected,
    ];
    return SizedBox(
      width: box,
      height: box,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Stack(
          alignment: Alignment.center,
          children: [
            for (var i = 0; i < colors.length; i++)
              Transform.translate(
                offset: Offset.fromDirection(
                  _c.value * 2 * math.pi * (i.isEven ? 1 : -1) +
                      i * 2 * math.pi / colors.length,
                  widget.size * (0.78 + 0.16 * (i % 2)),
                ),
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: colors[i],
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            TracklyLogoMark(size: widget.size),
          ],
        ),
      ),
    );
  }
}

// ================================================================= buttons

/// 44px round icon button: surface2 fill, 1px hairline, 20px icon.
class NocturneIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;
  final Color? borderColor;
  final Color? fillColor;
  final bool loading;
  final double size;
  final bool spinning;
  final bool showDot;

  const NocturneIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
    this.borderColor,
    this.fillColor,
    this.loading = false,
    this.size = 44,
    this.spinning = false,
    this.showDot = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = color ?? TracklyColors.text;
    Widget glyph = loading
        ? SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        : Icon(
            icon,
            size: size >= 44 ? 20 : 18,
            color: onPressed == null ? fg.withValues(alpha: 0.35) : fg,
          );
    if (spinning && !loading) glyph = Spinner(child: glyph);
    return Tooltip(
      message: tooltip,
      child: NocturneTappable(
        onTap: onPressed,
        semanticLabel: tooltip,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: fillColor ?? TracklyColors.surface2,
            shape: BoxShape.circle,
            border: Border.all(color: borderColor ?? TracklyColors.line),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              glyph,
              if (showDot)
                Positioned(
                  top: size * 0.2,
                  right: size * 0.2,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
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

/// Rotates its child continuously (0.9s) unless motion is off.
class Spinner extends StatefulWidget {
  final Widget child;
  final Duration period;

  const Spinner({
    super.key,
    required this.child,
    this.period = const Duration(milliseconds: 900),
  });

  @override
  State<Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<Spinner> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: widget.period);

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
  Widget build(BuildContext context) =>
      RotationTransition(turns: _c, child: widget.child);
}

enum NocturneButtonKind { solid, glass, danger, ghost }

/// Pill button. Solid = white fill/black text with a slow sheen sweep;
/// glass = surface2; danger = rejected tint; ghost = transparent.
class NocturneButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final NocturneButtonKind kind;
  final bool expand;
  final double height;
  final bool loading;

  const NocturneButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.kind = NocturneButtonKind.solid,
    this.expand = false,
    this.height = 48,
    this.loading = false,
  });

  const NocturneButton.glass({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = false,
    this.height = 48,
    this.loading = false,
  }) : kind = NocturneButtonKind.glass;

  const NocturneButton.danger({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = false,
    this.height = 48,
    this.loading = false,
  }) : kind = NocturneButtonKind.danger;

  @override
  State<NocturneButton> createState() => _NocturneButtonState();
}

class _NocturneButtonState extends State<NocturneButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sheen = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final run = widget.kind == NocturneButtonKind.solid &&
        widget.onPressed != null &&
        !TracklyMotion.off(context);
    run ? _sheen.repeat() : _sheen.stop();
  }

  @override
  void dispose() {
    _sheen.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    late Color fill, fg, border;
    switch (widget.kind) {
      case NocturneButtonKind.solid:
        fill = Colors.white;
        fg = Colors.black;
        border = Colors.white;
        break;
      case NocturneButtonKind.glass:
        fill = TracklyColors.surface2;
        fg = TracklyColors.text;
        border = TracklyColors.line2;
        break;
      case NocturneButtonKind.danger:
        fill = TracklyColors.tint(TracklyColors.rejected, 0.13);
        fg = TracklyColors.rejected;
        border = TracklyColors.rejected.withValues(alpha: 0.4);
        break;
      case NocturneButtonKind.ghost:
        fill = Colors.transparent;
        fg = TracklyColors.text2;
        border = Colors.transparent;
        break;
    }
    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.loading)
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        else if (widget.icon != null)
          Icon(widget.icon, size: 18, color: fg),
        if (widget.loading || widget.icon != null) const SizedBox(width: 8),
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ),
      ],
    );
    return Opacity(
      opacity: widget.onPressed == null ? 0.35 : 1,
      child: NocturneTappable(
        onTap: widget.onPressed,
        semanticLabel: widget.label,
        child: Container(
          height: widget.height,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(TracklyTheme.pillRadius),
            border: Border.all(color: border),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(TracklyTheme.pillRadius),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (widget.kind == NocturneButtonKind.solid)
                  Positioned.fill(
                    child: AnimatedBuilder(
                      animation: _sheen,
                      builder: (_, _) => CustomPaint(
                        painter: _SheenPainter(_sheen.value),
                      ),
                    ),
                  ),
                content,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SheenPainter extends CustomPainter {
  final double t;

  const _SheenPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    // The band crosses during the first 40% of the loop, then rests.
    final p = (t / 0.4);
    if (p > 1 || p <= 0) return;
    final x = -size.height + (size.width + size.height * 2) * p;
    final path = Path()
      ..moveTo(x, 0)
      ..lineTo(x + 18, 0)
      ..lineTo(x + 18 - size.height, size.height)
      ..lineTo(x - size.height, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0x12000000));
  }

  @override
  bool shouldRepaint(covariant _SheenPainter old) => old.t != t;
}

// ================================================================== pills

/// Filter pill: 40px high, surface1, hairline; selected = colour border and
/// 14% tint. No shadow.
class NocturnePill extends StatelessWidget {
  final String label;
  final int? count;
  final bool selected;
  final Color? color;
  final VoidCallback onTap;
  final IconData? icon;
  final bool dashed;

  const NocturnePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
    this.color,
    this.icon,
    this.dashed = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? Colors.white;
    final row = Row(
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
        if (icon != null) ...[
          Icon(icon, size: 16,
              color: selected ? TracklyColors.text : TracklyColors.text2),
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
    );
    final box = AnimatedContainer(
      duration: TracklyMotion.d(context, TracklyTheme.standardDuration),
      curve: TracklyTheme.smoothCurve,
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 15),
      decoration: BoxDecoration(
        color: selected
            ? TracklyColors.tint(c, 0.14)
            : (dashed ? Colors.transparent : TracklyColors.surface1),
        borderRadius: BorderRadius.circular(TracklyTheme.pillRadius),
        border: dashed && !selected
            ? null
            : Border.all(color: selected ? c : TracklyColors.line),
      ),
      child: row,
    );
    return NocturneTappable(
      onTap: onTap,
      selected: selected,
      semanticLabel: count == null ? label : '$label, $count',
      child: dashed && !selected
          ? DashedBorder(radius: TracklyTheme.pillRadius, child: box)
          : box,
    );
  }
}

/// Status tag: dot + name in the status colour.
class StatusTag extends StatelessWidget {
  final JobStatus status;

  const StatusTag(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = statusColor(status);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          status.label,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c),
        ),
      ],
    );
  }
}

// ============================================================ form controls

/// 56×32 toggle: off surface3 + line2, on success; white 24px thumb.
class NocturneToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String semanticLabel;

  const NocturneToggle({
    super.key,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final dur = TracklyMotion.d(context, const Duration(milliseconds: 350));
    return Semantics(
      toggled: value,
      child: NocturneTappable(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        semanticLabel: semanticLabel,
        child: AnimatedContainer(
          duration: dur,
          width: 56,
          height: 32,
          decoration: BoxDecoration(
            color: value ? TracklyColors.success : TracklyColors.surface3,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: value ? TracklyColors.success : TracklyColors.line2,
            ),
          ),
          child: AnimatedAlign(
            duration: dur,
            curve: TracklyTheme.springCurve,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Container(
                width: 24,
                height: 24,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Segmented control: black pill with a white sliding selection.
/// [selected] may be -1 for "no selection".
class NocturneSegmented extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final double height;

  const NocturneSegmented({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
    this.height = 44,
  });

  @override
  Widget build(BuildContext context) {
    final n = labels.length;
    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(TracklyTheme.pillRadius),
        border: Border.all(color: TracklyColors.line),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth / n;
          return Stack(
            children: [
              if (selected >= 0)
                AnimatedPositioned(
                  duration: TracklyMotion.d(
                      context, const Duration(milliseconds: 500)),
                  curve: TracklyTheme.springCurve,
                  left: w * selected,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius:
                          BorderRadius.circular(TracklyTheme.pillRadius),
                    ),
                  ),
                ),
              Row(
                children: [
                  for (var i = 0; i < n; i++)
                    Expanded(
                      child: NocturneTappable(
                        onTap: () => onSelect(i),
                        selected: i == selected,
                        semanticLabel: labels[i],
                        pressedScale: 1,
                        child: Center(
                          child: AnimatedDefaultTextStyle(
                            duration: TracklyMotion.d(
                                context, TracklyTheme.fastDuration),
                            style: TextStyle(
                              fontFamily: TracklyTheme.fontBody,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: i == selected
                                  ? Colors.black
                                  : TracklyColors.text2,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(labels[i], maxLines: 1),
                              ),
                            ),
                          ),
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
}

/// Bento / settings tile: surface1, radius 26, padding 18, hairline.
class NocturneTile extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  const NocturneTile({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(18),
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: TracklyColors.surface1,
        borderRadius: BorderRadius.circular(TracklyTheme.tileRadius),
        border: Border.all(color: TracklyColors.line),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return NocturneTappable(
      onTap: onTap,
      pressedScale: 0.98,
      borderRadius: BorderRadius.circular(TracklyTheme.tileRadius),
      child: box,
    );
  }
}

// ========================================================== decoration bits

/// Paints a dashed rounded border around [child].
class DashedBorder extends StatelessWidget {
  final Widget child;
  final double radius;
  final Color color;

  const DashedBorder({
    super.key,
    required this.child,
    required this.radius,
    this.color = TracklyColors.line2,
  });

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: _DashPainter(radius, color),
        child: child,
      );
}

class _DashPainter extends CustomPainter {
  final double radius;
  final Color color;

  const _DashPainter(this.radius, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(radius, size.shortestSide / 2);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(r),
      ).deflate(0.5));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color;
    for (final PathMetric m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 5), paint);
        d += 9;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) =>
      old.radius != radius || old.color != color;
}

/// Skeleton block: shimmers surface1 → surface3 → surface1 (1.4s).
class SkeletonBox extends StatefulWidget {
  final double? width;
  final double height;
  final double radius;

  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = 10,
  });

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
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
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final t = 1 - (2 * _c.value - 1).abs();
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: Color.lerp(
                TracklyColors.surface1, TracklyColors.surface3, t),
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        );
      },
    );
  }
}

/// Number that counts up from 0 (1.1s ease-out) unless motion is off.
class CountUpText extends StatelessWidget {
  final num value;
  final TextStyle style;
  final String suffix;

  /// Identifies this number across rebuilds. It counts up from 0 only the
  /// first time; when the widget is rebuilt later (e.g. scrolled back into
  /// view) it starts from the value it last showed, so it never replays.
  final String? id;

  static final Map<String, double> _lastShown = {};

  const CountUpText(
    this.value, {
    super.key,
    required this.style,
    this.suffix = '',
    this.id,
  });

  @override
  Widget build(BuildContext context) {
    final end = value.toDouble();
    final begin = id == null ? 0.0 : (_lastShown[id!] ?? 0.0);
    if (id != null) _lastShown[id!] = end;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: begin, end: end),
      duration: TracklyMotion.d(context, const Duration(milliseconds: 1100)),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => Text('${v.round()}$suffix', style: style),
    );
  }
}

/// Empty state: rotating dashed ring, floating icon, title, body, action.
class NocturneEmptyState extends StatefulWidget {
  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  const NocturneEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  @override
  State<NocturneEmptyState> createState() => _NocturneEmptyStateState();
}

class _NocturneEmptyStateState extends State<NocturneEmptyState>
    with TickerProviderStateMixin {
  late final AnimationController _ring =
      AnimationController(vsync: this, duration: const Duration(seconds: 24));
  late final AnimationController _float =
      AnimationController(vsync: this, duration: const Duration(seconds: 4));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TracklyMotion.off(context)) {
      _ring.stop();
      _float.stop();
    } else {
      _ring.repeat();
      _float.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ring.dispose();
    _float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 110,
              height: 110,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  RotationTransition(
                    turns: _ring,
                    child: const DashedBorder(
                      radius: 55,
                      child: SizedBox(width: 110, height: 110),
                    ),
                  ),
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: TracklyColors.line),
                    ),
                  ),
                  AnimatedBuilder(
                    animation: _float,
                    builder: (_, child) => Transform.translate(
                      offset: Offset(
                          0,
                          -8 *
                              Curves.easeInOut.transform(_float.value) +
                              4),
                      child: child,
                    ),
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        color: TracklyColors.surface2,
                        shape: BoxShape.circle,
                        border: Border.all(color: TracklyColors.line2),
                      ),
                      child: Icon(widget.icon,
                          size: 26, color: TracklyColors.text),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: TracklyTheme.fontDisplay,
                fontSize: 22,
                fontWeight: FontWeight.w600,
                color: TracklyColors.text,
              ),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: Text(
                widget.body,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  height: 1.45,
                  color: TracklyColors.text2,
                ),
              ),
            ),
            if (widget.action != null) ...[
              const SizedBox(height: 20),
              widget.action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Circular countdown ring (Delete Bin): flat success arc, test under 14 days.
class CountdownRing extends StatelessWidget {
  final double fraction;
  final int daysLeft;
  final double size;
  final Widget child;

  const CountdownRing({
    super.key,
    required this.fraction,
    required this.daysLeft,
    required this.child,
    this.size = 54,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: fraction.clamp(0, 1).toDouble()),
        duration: TracklyMotion.d(context, const Duration(milliseconds: 1100)),
        curve: TracklyTheme.smoothCurve,
        builder: (_, v, c) => CustomPaint(
          painter: _ArcPainter(
            v,
            daysLeft < 14 ? TracklyColors.test : TracklyColors.success,
          ),
          child: c,
        ),
        child: Center(child: child),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  final double v;
  final Color color;

  const _ArcPainter(this.v, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(1.5);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = TracklyColors.surface3;
    canvas.drawArc(rect, 0, 2 * math.pi, false, track);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * v, false, arc);
  }

  @override
  bool shouldRepaint(covariant _ArcPainter old) =>
      old.v != v || old.color != color;
}

// ==================================================================== toast

/// Glass pill toast at the top with a success check badge.
void showNocturneToast(BuildContext context, String message,
    {bool error = false}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => _Toast(
      message: message,
      error: error,
      onDone: () => entry.remove(),
    ),
  );
  overlay.insert(entry);
}

class _Toast extends StatefulWidget {
  final String message;
  final bool error;
  final VoidCallback onDone;

  const _Toast({
    required this.message,
    required this.error,
    required this.onDone,
  });

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _c.forward();
    _timer = Timer(const Duration(milliseconds: 2600), () async {
      if (!mounted) return;
      await _c.reverse();
      widget.onDone();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final badge = widget.error ? TracklyColors.rejected : TracklyColors.success;
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 12,
      left: 20,
      right: 20,
      child: IgnorePointer(
        child: FadeTransition(
          opacity: _c,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, -0.4), end: Offset.zero)
                .animate(CurvedAnimation(
                    parent: _c, curve: TracklyTheme.smoothCurve)),
            child: Center(
              child: Semantics(
                liveRegion: true,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(TracklyTheme.pillRadius),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: TracklyColors.glassBlur,
                      sigmaY: TracklyColors.glassBlur,
                    ),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
                      decoration: BoxDecoration(
                        color: TracklyColors.glass,
                        borderRadius:
                            BorderRadius.circular(TracklyTheme.pillRadius),
                        border: Border.all(color: TracklyColors.line2),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: badge,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              widget.error
                                  ? Icons.priority_high_rounded
                                  : Icons.check_rounded,
                              size: 14,
                              color: Colors.black,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              widget.message,
                              style: const TextStyle(
                                fontFamily: TracklyTheme.fontBody,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: TracklyColors.text,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ===================================================================== dock

/// Floating glass dock: three tabs, sliding highlight under the active one.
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
    return Padding(
      padding: EdgeInsets.fromLTRB(34, 0, 34, 14 + bottom),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(34),
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: TracklyColors.glassBlur,
            sigmaY: TracklyColors.glassBlur,
          ),
          child: Container(
            height: 64,
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: TracklyColors.glass,
              borderRadius: BorderRadius.circular(34),
              border: Border.all(color: TracklyColors.line),
            ),
            child: LayoutBuilder(
              builder: (context, c) {
                final w = c.maxWidth / _tabs.length;
                return Stack(
                  children: [
                    AnimatedPositioned(
                      duration: TracklyMotion.d(
                          context, const Duration(milliseconds: 550)),
                      curve: TracklyTheme.springCurve,
                      left: w * current,
                      width: w,
                      top: 0,
                      height: 50,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0x17FFFFFF),
                          borderRadius: BorderRadius.circular(25),
                          border: Border.all(color: const Color(0x14FFFFFF)),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < _tabs.length; i++)
                          Expanded(
                            child: NocturneTappable(
                              onTap: () => onSelect(i),
                              selected: i == current,
                              semanticLabel: _tabs[i].$2,
                              child: SizedBox(
                                height: 50,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      _tabs[i].$1,
                                      size: 21,
                                      color: i == current
                                          ? Colors.white
                                          : TracklyColors.text3,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _tabs[i].$2,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: i == current
                                            ? Colors.white
                                            : TracklyColors.text3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Screen title block used by Insights and Settings.
class NocturneTitle extends StatelessWidget {
  final String title;
  final String? subtitle;

  const NocturneTitle(this.title, {super.key, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: TracklyTheme.fontDisplay,
              fontSize: 34,
              fontWeight: FontWeight.w700,
              letterSpacing: -1,
              color: TracklyColors.text,
            ),
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(subtitle!,
                  style: const TextStyle(color: TracklyColors.text2)),
            ),
        ],
      ),
    );
  }
}

/// Section heading (Space Grotesk 20/600).
class NocturneHeading extends StatelessWidget {
  final String text;

  const NocturneHeading(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(
          text,
          style: const TextStyle(
            fontFamily: TracklyTheme.fontDisplay,
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: TracklyColors.text,
          ),
        ),
      );
}

/// Overline label: mono 12, uppercase, wide tracking, text3.
class NocturneOverline extends StatelessWidget {
  final String text;

  const NocturneOverline(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontFamily: TracklyTheme.fontMono,
          fontSize: 12,
          letterSpacing: 1.9,
          color: TracklyColors.text3,
        ),
      );
}
