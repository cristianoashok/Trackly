import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme/trackly_theme.dart';

/// Design 2 "Nocturne": pure black canvas on every screen. No glows, no
/// gradients. (Class name kept so existing screens keep compiling.)
class TracklyBackdrop extends StatelessWidget {
  final Widget child;

  const TracklyBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseBg = isDark ? TracklyTheme.darkCanvas : TracklyTheme.lightCanvas;
    return ColoredBox(color: baseBg, child: child);
  }
}

/// Flat surface: solid fill, 1px hairline border, no shadow, no gradient.
/// With [enableBlur] it becomes a "glass bar" (rgba(8,8,10,.82) + 20px blur)
/// as used by the dock, detail footer and floating bars.
/// (Class name kept so existing screens keep compiling.)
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
    this.borderRadius = TracklyTheme.cardRadius,
    this.padding,
    this.margin,
    this.tintColor,
    this.borderColor,
    this.borderWidth = 1.0,
    this.enableBlur = false,
    this.blurSigma = TracklyColors.glassBlur,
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

    // Fill: glass bar when blurred, otherwise surface level 1.
    Color fill;
    if (isDark) {
      fill = widget.enableBlur
          ? TracklyColors.glass
          : TracklyColors.surface1;
    } else {
      fill = Colors.white.withValues(alpha: widget.enableBlur ? 0.80 : 0.92);
    }
    // A tint is a subtle status wash (12%), never a glow.
    if (widget.tintColor != null) {
      fill = Color.alphaBlend(
        widget.tintColor!.withValues(alpha: isDark ? 0.12 : 0.08),
        fill,
      );
    }

    final resolvedBorderColor = widget.borderColor ??
        (isDark
            ? (widget.enableBlur ? TracklyColors.line2 : TracklyColors.line)
            : const Color(0xFF0F172A).withValues(alpha: 0.10));

    final radius = BorderRadius.circular(widget.borderRadius);

    Widget content = Container(
      padding: widget.padding,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: radius,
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
          splashColor: Colors.white.withValues(alpha: isDark ? 0.06 : 0.08),
          highlightColor: Colors.white.withValues(alpha: isDark ? 0.04 : 0.12),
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

    Widget framed = Container(margin: widget.margin, child: content);

    if (isInteractive && !disableAnimations) {
      framed = AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 350),
        curve: TracklyTheme.springCurve,
        child: framed,
      );
    }

    return framed;
  }
}

/// Solid black app bar with a hairline bottom edge (no blur, no tint).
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
        ? TracklyColors.bg
        : Colors.white.withValues(alpha: 0.92);
    final hairline = isDark
        ? TracklyColors.line
        : const Color(0xFF0F172A).withValues(alpha: 0.07);

    return AppBar(
      leading: leading,
      titleSpacing: leading == null ? titleSpacing : 4,
      title: title,
      actions: actions,
      backgroundColor: Colors.transparent,
      flexibleSpace: DecoratedBox(
        decoration: BoxDecoration(
          color: barColor,
          border: Border(bottom: BorderSide(color: hairline, width: 1)),
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// Smooth upward fade-and-slide route respecting reduced-motion preferences.
class TracklyPageRoute<T> extends PageRouteBuilder<T> {
  TracklyPageRoute({required WidgetBuilder builder})
      : super(
          transitionDuration: TracklyTheme.smoothDuration,
          reverseTransitionDuration: const Duration(milliseconds: 220),
          pageBuilder: (context, _, _) => builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            if (MediaQuery.disableAnimationsOf(context)) {
              return child;
            }
            final curved = CurvedAnimation(
              parent: animation,
              curve: TracklyTheme.smoothCurve,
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

/// One-shot entrance (rise + fade, staggered 45ms, max 9 steps) that keeps
/// layout bounds intact and disables itself under reduced motion.
class GlassEntrance extends StatefulWidget {
  final Widget child;
  final int index;

  /// When false the child simply appears (no fade/slide). Lets a list keep
  /// the same widget type for every row, so rows keep their state.
  final bool animate;

  const GlassEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.animate = true,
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
    final step = widget.index.clamp(0, 9);
    final totalMs = 480 + step * 45;
    final startFraction = step == 0 ? 0.0 : (step * 45) / totalMs;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Interval(startFraction, 1.0, curve: TracklyTheme.smoothCurve),
    );
    _opacity = Tween<double>(begin: 0.0, end: 1.0).animate(curved);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.03),
      end: Offset.zero,
    ).animate(curved);

    if (widget.animate) {
      _controller.forward();
    } else {
      _controller.value = 1;
    }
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

/// Bottom sheet: solid #050508, 30px top corners, 1px strong hairline,
/// scrim .78. No blur, no top highlight, no shadow.
Future<T?> showFrostedModalSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: TracklyColors.scrimSheet,
    builder: (ctx) {
      final isDark = Theme.of(ctx).brightness == Brightness.dark;
      final sheetBg = isDark
          ? TracklyColors.sheet
          : Colors.white.withValues(alpha: 0.96);
      final border = isDark
          ? TracklyColors.line2
          : const Color(0xFF0F172A).withValues(alpha: 0.10);
      const topRadius =
          BorderRadius.vertical(top: Radius.circular(TracklyTheme.sheetRadius));

      return ClipRRect(
        borderRadius: topRadius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: topRadius,
            border: Border(
              top: BorderSide(color: border, width: 1),
              left: BorderSide(color: border, width: 1),
              right: BorderSide(color: border, width: 1),
            ),
          ),
          child: builder(ctx),
        ),
      );
    },
  );
}
