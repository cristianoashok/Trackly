import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/trackly_theme.dart';
import 'nocturne_widgets.dart';

/// Three quick-pick cards (7 / 30 / 60 days) plus a native date button.
class StartDateCards extends StatelessWidget {
  final DateTime selected;
  final ValueChanged<DateTime> onChanged;

  const StartDateCards({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  static DateTime daysAgo(int days) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: days));
  }

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: selected,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
    );
    if (picked != null) {
      onChanged(DateTime(picked.year, picked.month, picked.day));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (final d in const [7, 30, 60]) ...[
              if (d != 7) const SizedBox(width: 10),
              Expanded(child: _card(d)),
            ],
          ],
        ),
        const SizedBox(height: 12),
        NocturneButton.glass(
          label: 'Start date: ${DateFormat('MMM d, yyyy').format(selected)}',
          icon: Icons.calendar_today_rounded,
          expand: true,
          onPressed: () => _pick(context),
        ),
      ],
    );
  }

  Widget _card(int days) {
    final isSel = selected == daysAgo(days);
    return NocturneTappable(
      onTap: () => onChanged(daysAgo(days)),
      selected: isSel,
      semanticLabel: '$days days ago',
      borderRadius: BorderRadius.circular(TracklyTheme.cardRadius),
      child: AnimatedContainer(
        duration: TracklyTheme.standardDuration,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: isSel ? Colors.white : TracklyColors.surface1,
          borderRadius: BorderRadius.circular(TracklyTheme.cardRadius),
          border: Border.all(
              color: isSel ? Colors.white : TracklyColors.line),
        ),
        child: Column(
          children: [
            Text(
              '$days',
              style: TextStyle(
                fontFamily: TracklyTheme.fontDisplay,
                fontSize: 34,
                fontWeight: FontWeight.w700,
                height: 1.1,
                color: isSel ? Colors.black : TracklyColors.text,
              ),
            ),
            Text(
              'days ago',
              style: TextStyle(
                fontSize: 12,
                color: isSel ? Colors.black : TracklyColors.text2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One-time prompt shown on the very first email scan asking when the user
/// started applying for jobs. Pops with the chosen date.
class FirstScanDialog extends StatefulWidget {
  const FirstScanDialog({super.key});

  @override
  State<FirstScanDialog> createState() => _FirstScanDialogState();
}

class _FirstScanDialogState extends State<FirstScanDialog> {
  DateTime _selectedDate = StartDateCards.daysAgo(30);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(Icons.radar_rounded, size: 30, color: TracklyColors.text),
      title: const Text('When did you start applying?'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'This is a one-time setup. Trackly will scan from this date through today, '
              'fingerprint every checked email, and from tomorrow onward only scan '
              'yesterday + today so it never repeats work.',
              style: TextStyle(height: 1.45, color: TracklyColors.text2),
            ),
            const SizedBox(height: 18),
            StartDateCards(
              selected: _selectedDate,
              onChanged: (d) => setState(() => _selectedDate = d),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        NocturneButton(
          label: 'Start scanning',
          icon: Icons.radar_rounded,
          height: 44,
          onPressed: () => Navigator.of(context).pop(_selectedDate),
        ),
      ],
    );
  }
}
