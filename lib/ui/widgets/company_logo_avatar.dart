import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../../models/job_application.dart';
import '../theme/trackly_theme.dart';

/// Company logo tile.
///
/// Shows the real company logo (favicon service) when one loads, on a light
/// tile so dark logos stay readable. Otherwise shows a generated geometric
/// mark on a dark surface tile (Design 2 fallback, no letter monogram).
class CompanyLogoAvatar extends StatelessWidget {
  final String company;
  final String? domain;
  final Color accentColor; // kept for API compatibility
  final double size;

  const CompanyLogoAvatar({
    super.key,
    required this.company,
    this.domain,
    required this.accentColor,
    this.size = 42,
  });

  static const List<Color> _palette = [
    Color(0xFF3DA9FF),
    Color(0xFFB07CFF),
    Color(0xFF2BFFA8),
    Color(0xFFFFB224),
    Color(0xFFFF6FA3),
    Color(0xFF22D3EE),
    Color(0xFFD4FF3A),
    Color(0xFFFF8A5C),
  ];

  /// Same hash as the prototype: h = h*31 + codeUnit, 32-bit, seed 7.
  static int _hash(String s) {
    var h = 7;
    for (final c in s.codeUnits) {
      h = (h * 31 + c) & 0xFFFFFFFF;
    }
    return h;
  }

  @override
  Widget build(BuildContext context) {
    final resolvedDomain = (domain != null && domain!.trim().isNotEmpty)
        ? domain!.trim()
        : JobApplication.inferCompanyDomain(company);
    final radius = BorderRadius.circular(size * 0.3);
    final h = _hash(company.trim().toLowerCase());
    final markColor = _palette[h % _palette.length];
    final markKind = (h >> 3) % 8;

    Widget fallbackTile() {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: TracklyColors.surface2,
          borderRadius: radius,
          border: Border.all(color: TracklyColors.line2),
        ),
        child: SizedBox(
          width: size * 0.62,
          height: size * 0.62,
          child: CustomPaint(painter: _MarkPainter(markKind, markColor)),
        ),
      );
    }

    if (resolvedDomain == null) {
      return fallbackTile();
    }

    final logoUrl =
        'https://www.google.com/s2/favicons?domain=${Uri.encodeComponent(resolvedDomain)}&sz=128';

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFFF4F4F6),
        borderRadius: radius,
        border: Border.all(color: TracklyColors.line2),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.network(
        logoUrl,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => fallbackTile(),
        frameBuilder: (_, child, frame, wasSynchronouslyLoaded) {
          if (frame == null) return fallbackTile();
          final padded = Padding(
            padding: EdgeInsets.all(size * 0.14),
            child: child,
          );
          if (wasSynchronouslyLoaded) return padded;
          return TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 220),
            curve: TracklyTheme.smoothCurve,
            builder: (_, opacity, c) => Opacity(opacity: opacity, child: c),
            child: padded,
          );
        },
      ),
    );
  }
}

/// Eight flat geometric marks on a 40x40 grid (see handoff spec section 2.2).
class _MarkPainter extends CustomPainter {
  final int kind;
  final Color color;

  const _MarkPainter(this.kind, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 40, size.height / 40);
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..isAntiAlias = true;

    RRect rr(double x, double y, double w, double h, double r) =>
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

    switch (kind) {
      case 0: // filled circle + outlined circle
        canvas.drawCircle(const Offset(15, 20), 8, fill);
        canvas.drawCircle(const Offset(25, 20), 8, stroke);
        break;
      case 1: // triangle
        canvas.drawPath(
          Path()
            ..moveTo(20, 9)
            ..lineTo(31, 30)
            ..lineTo(9, 30)
            ..close(),
          fill,
        );
        break;
      case 2: // three ascending bars
        canvas.drawRRect(rr(9, 21, 5.5, 10, 1.5), fill);
        canvas.drawRRect(rr(17.3, 15, 5.5, 16, 1.5), fill);
        canvas.drawRRect(rr(25.5, 9, 5.5, 22, 1.5), fill);
        break;
      case 3: // diamond
        canvas.drawPath(
          Path()
            ..moveTo(20, 8)
            ..lineTo(32, 20)
            ..lineTo(20, 32)
            ..lineTo(8, 20)
            ..close(),
          fill,
        );
        break;
      case 4: // thick ring
        canvas.drawCircle(
          const Offset(20, 20),
          9.5,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..isAntiAlias = true,
        );
        break;
      case 5: // half disc over a bar
        canvas.drawPath(
          Path()
            ..moveTo(9, 24)
            ..arcToPoint(
              const Offset(31, 24),
              radius: const Radius.circular(11),
              clockwise: true,
            )
            ..close(),
          fill,
        );
        canvas.drawRRect(rr(9, 27, 22, 4, 2), fill);
        break;
      case 6: // plus
        canvas.drawRRect(rr(16, 8, 8, 24, 2), fill);
        canvas.drawRRect(rr(8, 16, 24, 8, 2), fill);
        break;
      default: // 2x2 squares, one outlined
        canvas.drawRRect(rr(9, 9, 9.5, 9.5, 2.5), fill);
        canvas.drawRRect(rr(21.5, 9, 9.5, 9.5, 2.5), fill);
        canvas.drawRRect(rr(9, 21.5, 9.5, 9.5, 2.5), fill);
        canvas.drawRRect(rr(21.5, 21.5, 9.5, 9.5, 2.5), stroke);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _MarkPainter old) =>
      old.kind != kind || old.color != color;
}
