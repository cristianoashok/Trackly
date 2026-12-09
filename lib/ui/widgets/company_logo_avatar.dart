import 'package:material_ui/material_ui.dart';

import '../../models/job_application.dart';

/// Displays the official company logo inside a rounded glossy badge,
/// gracefully falling back to a tinted initial monogram.
class CompanyLogoAvatar extends StatelessWidget {
  final String company;
  final String? domain;
  final Color accentColor;
  final double size;

  const CompanyLogoAvatar({
    super.key,
    required this.company,
    this.domain,
    required this.accentColor,
    this.size = 42,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedDomain = (domain != null && domain!.trim().isNotEmpty)
        ? domain!.trim()
        : JobApplication.inferCompanyDomain(company);
    final initial =
        company.trim().isNotEmpty ? company.trim()[0].toUpperCase() : '?';
    final radius = BorderRadius.circular(13);

    Widget fallbackBadge() {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accentColor.withValues(alpha: isDark ? 0.24 : 0.16),
              accentColor.withValues(alpha: isDark ? 0.10 : 0.07),
            ],
          ),
          borderRadius: radius,
          border: Border.all(
            color: accentColor.withValues(alpha: 0.26),
          ),
        ),
        child: Text(
          initial,
          style: TextStyle(
            fontSize: size * 0.42,
            fontWeight: FontWeight.w700,
            color: accentColor,
          ),
        ),
      );
    }

    if (resolvedDomain == null) {
      return fallbackBadge();
    }

    final logoUrl =
        'https://www.google.com/s2/favicons?domain=${Uri.encodeComponent(resolvedDomain)}&sz=128';

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: isDark ? 0.94 : 0.98),
        borderRadius: radius,
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.22)
              : const Color(0xFF0F172A).withValues(alpha: 0.08),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.06),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.network(
        logoUrl,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => fallbackBadge(),
        frameBuilder: (_, child, frame, wasSynchronouslyLoaded) {
          if (frame == null) return fallbackBadge();
          final padded = Padding(
            padding: const EdgeInsets.all(5.5),
            child: child,
          );
          if (wasSynchronouslyLoaded) return padded;
          return TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            builder: (_, opacity, c) => Opacity(opacity: opacity, child: c),
            child: padded,
          );
        },
      ),
    );
  }
}
