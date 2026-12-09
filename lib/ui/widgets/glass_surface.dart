import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme/trackly_theme.dart';

/// Atmospheric dark/light backdrop behind Trackly screens so frosted glass
/// cards and blurred bars refract subtle indigo/violet depth without visual noise.
class TracklyBackdrop extends StatelessWidget {
  final Widget child;

  const TracklyBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseBg = isDark ? TracklyTheme.darkCanvas : TracklyTheme.lightCanvas;

    return Container(
      color: baseBg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _AmbientGlowPainter(isDark: isDark),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _AmbientGlowPainter extends CustomPainter {
  final bool isDark;

  const _AmbientGlowPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final topRightCenter = Offset(size.width * 0.88, size.height * 0.08);
    final topRightRadius = size.shortestSide * 0.72;
    final topRightPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          (isDark ? const Color(0xFF4338CA) : const Color(0xFF6366F1))
              .withValues(alpha: isDark ? 0.22 : 0.11),
          Colors.transparent,
        ],
      ).createShader(
        Rect.fromCircle(center: topRightCenter, radius: topRightRadius),
      );
    canvas.drawCircle(topRightCenter, topRightRadius, topRightPaint);

    final bottomLeftCenter = Offset(size.width * 0.12, size.height * 0.78);
    final bottomLeftRadius = size.shortestSide * 0.68;
    final bottomLeftPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          (isDark ? TracklyTheme.accentViolet : TracklyTheme.accentSky)
              .withValues(alpha: isDark ? 0.14 : 0.10),
          Colors.transparent,
        ],
      ).createShader(
        Rect.fromCircle(center: bottomLeftCenter, radius: bottomLeftRadius),
      );
    canvas.drawCircle(bottomLeftCenter, bottomLeftRadius, bottomLeftPaint);
  }

  @override
  bool shouldRepaint(covariant _AmbientGlowPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

/// Faded glossy surface with top-to-bottom specular sheen, hairline rim border,
/// and optional BackdropFilter Gaussian blur (for headers, sheets, hero panels).
class GlassSurface extends StatefulWidget {
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? tintColor;
  final Color? borderColor;
  final double borderWidth;
  final bool enableBlur;
  final double blurSigma;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 18,
    this.padding,
    this.margin,
    this.tintColor,
    this.borderColor,
    this.borderWidth = 1.0,
    this.enableBlur = false,
    this.blurSigma = 16,
    this.onTap,
    this.onLongPress,
  });

  @override
  State<GlassSurface> createState() => _GlassSurfaceState();
}

class _GlassSurfaceState extends State<GlassSurface> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final isInteractive = widget.onTap != null || widget.onLongPress != null;

    final topAlpha = isDark ? 0.095 : 0.86;
    final bottomAlpha = isDark ? 0.032 : 0.56;

    final baseTop = isDark
        ? Colors.white.withValues(alpha: topAlpha)
        : Colors.white.withValues(alpha: topAlpha);
    final baseBottom = isDark
        ? Colors.white.withValues(alpha: bottomAlpha)
        : Colors.white.withValues(alpha: bottomAlpha);

    final topColor = widget.tintColor != null
        ? Color.alphaBlend(
            widget.tintColor!.withValues(alpha: isDark ? 0.13 : 0.09),
            baseTop,
          )
        : baseTop;
    final bottomColor = widget.tintColor != null
        ? Color.alphaBlend(
            widget.tintColor!.withValues(alpha: isDark ? 0.04 : 0.03),
            baseBottom,
          )
        : baseBottom;

    final resolvedBorderColor = widget.borderColor ??
        (isDark
            ? Colors.white.withValues(alpha: 0.13)
            : Colors.white.withValues(alpha: 0.90));
    final outerShadowColor = isDark
        ? Colors.black.withValues(alpha: 0.24)
        : const Color(0xFF0F172A).withValues(alpha: 0.055);

    final radius = BorderRadius.circular(widget.borderRadius);

    Widget content = Container(
      padding: widget.padding,
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [topColor, bottomColor],
        ),
        border: Border.all(
          color: resolvedBorderColor,
          width: widget.borderWidth,
        ),
      ),
      child: widget.child,
    );

    if (isInteractive) {
      content = Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          onHighlightChanged: (active) {
            if (!disableAnimations && mounted && _pressed != active) {
              setState(() => _pressed = active);
            }
          },
          splashColor: Theme.of(context)
              .colorScheme
              .primary
              .withValues(alpha: isDark ? 0.14 : 0.08),
          highlightColor: Colors.white.withValues(alpha: isDark ? 0.06 : 0.18),
          child: content,
        ),
      );
    }

    if (widget.enableBlur) {
      content = ClipRRect(
        borderRadius: radius,
        child: RepaintBoundary(
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: widget.blurSigma,
              sigmaY: widget.blurSigma,
            ),
            child: content,
          ),
        ),
      );
    }

    Widget framed = Container(
      margin: widget.margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: outerShadowColor,
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: content,
    );

    if (isInteractive && !disableAnimations) {
      framed = AnimatedScale(
        scale: _pressed ? 0.985 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: framed,
      );
    }

    return framed;
  }
}

/// Frosted glass AppBar with Gaussian backdrop blur and a hairline bottom edge.
class FrostedAppBar extends StatelessWidget implements PreferredSizeWidget {
  final Widget title;
  final List<Widget>? actions;
  final Widget? leading;
  final double titleSpacing;

  const FrostedAppBar({
    super.key,
    required this.title,
    this.actions,
    this.leading,
    this.titleSpacing = 12,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final barColor = isDark
        ? TracklyTheme.darkCanvas.withValues(alpha: 0.74)
        : Colors.white.withValues(alpha: 0.78);
    final hairline = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : const Color(0xFF0F172A).withValues(alpha: 0.07);

    return AppBar(
      leading: leading,
      titleSpacing: leading == null ? titleSpacing : 4,
      title: title,
      actions: actions,
      backgroundColor: Colors.transparent,
      flexibleSpace: ClipRect(
        child: RepaintBoundary(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: barColor,
                border: Border(
                  bottom: BorderSide(color: hairline, width: 0.8),
                ),
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

/// Smooth upward fade-and-slide route respecting reduced-motion preferences.
class TracklyPageRoute<T> extends PageRouteBuilder<T> {
  TracklyPageRoute({required WidgetBuilder builder})
      : super(
          transitionDuration: TracklyTheme.standardDuration,
          reverseTransitionDuration: const Duration(milliseconds: 190),
          pageBuilder: (context, _, _) => builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            if (MediaQuery.disableAnimationsOf(context)) {
              return child;
            }
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.035),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            );
          },
        );
}

/// Subtle one-shot entrance motion for cards/sections that keeps layout bounds
/// intact and disables itself when the OS requests reduced motion.
class GlassEntrance extends StatefulWidget {
  final Widget child;
  final int index;

  const GlassEntrance({
    super.key,
    required this.child,
    this.index = 0,
  });

  @override
  State<GlassEntrance> createState() => _GlassEntranceState();
}

class _GlassEntranceState extends State<GlassEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    final step = widget.index.clamp(0, 6);
    final totalMs = 280 + step * 35;
    final startFraction = step == 0 ? 0.0 : (step * 35) / totalMs;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Interval(startFraction, 1.0, curve: Curves.easeOutCubic),
    );
    _opacity = Tween<double>(begin: 0.15, end: 1.0).animate(curved);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.02),
      end: Offset.zero,
    ).animate(curved);

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: widget.child,
      ),
    );
  }
}

/// Opens a frosted-glass modal bottom sheet with consistent scrim and blur.
Future<T?> showFrostedModalSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.46),
    builder: (ctx) {
      final isDark = Theme.of(ctx).brightness == Brightness.dark;
      final sheetBg = isDark
          ? const Color(0xFF111829).withValues(alpha: 0.88)
          : Colors.white.withValues(alpha: 0.90);
      final border = isDark
          ? Colors.white.withValues(alpha: 0.14)
          : Colors.white.withValues(alpha: 0.95);

      return ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: RepaintBoundary(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: Container(
              decoration: BoxDecoration(
                color: sheetBg,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(28)),
                border: Border(
                  top: BorderSide(color: border, width: 1.0),
                  left: BorderSide(color: border, width: 0.6),
                  right: BorderSide(color: border, width: 0.6),
                ),
              ),
              child: builder(ctx),
            ),
          ),
        ),
      );
    },
  );
}
