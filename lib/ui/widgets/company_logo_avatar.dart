import 'package:material_ui/material_ui.dart';

import '../../models/job_application.dart';

/// Displays the official company logo using the company domain (or fallback
/// domain guess), gracefully falling back to a styled initial badge.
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
    final resolvedDomain = (domain != null && domain!.trim().isNotEmpty)
        ? domain!.trim()
        : JobApplication.inferCompanyDomain(company);
    final initial =
        company.trim().isNotEmpty ? company.trim()[0].toUpperCase() : '?';

    Widget fallbackBadge() {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: accentColor.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          initial,
          style: TextStyle(
            fontSize: size * 0.42,
            fontWeight: FontWeight.bold,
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.network(
        logoUrl,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => fallbackBadge(),
        frameBuilder: (_, child, frame, _) {
          if (frame == null) return fallbackBadge();
          return Padding(
            padding: const EdgeInsets.all(5),
            child: child,
          );
        },
      ),
    );
  }
}
