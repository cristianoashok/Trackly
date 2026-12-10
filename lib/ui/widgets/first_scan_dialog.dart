import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../theme/trackly_theme.dart';
import 'nocturne_widgets.dart';

/// One-time prompt shown on the very first email scan asking when the user
/// started applying for jobs.
class FirstScanDialog extends StatefulWidget {
  const FirstScanDialog({super.key});

  @override
  State<FirstScanDialog> createState() => _FirstScanDialogState();
}

class _FirstScanDialogState extends State<FirstScanDialog> {
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day)
        .subtract(const Duration(days: 30));
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
    );
    if (picked != null) {
      setState(() {
        _selectedDate = DateTime(picked.year, picked.month, picked.day);
      });
    }
  }

  void _setDaysAgo(int days) {
    final now = DateTime.now();
    setState(() {
      _selectedDate = DateTime(now.year, now.month, now.day)
          .subtract(Duration(days: days));
    });
  }

  bool _isDaysAgo(int days) {
    final now = DateTime.now();
    final target = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: days));
    return _selectedDate == target;
  }

  @override
  Widget build(BuildContext context) {
    final formatted = DateFormat('MMM d, yyyy').format(_selectedDate);
    return AlertDialog(
      icon: const Icon(Icons.radar_rounded, size: 30, color: TracklyColors.text),
      title: const Text('When did you start applying?'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              style: TextStyle(height: 1.45, color: TracklyColors.text2),
              'This is a one-time setup. Trackly will scan from this date through today, '
              'fingerprint every checked email, and from tomorrow onward only scan '
              'yesterday + today so it never repeats work.',
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                NocturnePill(
                  label: '7 days ago',
                  selected: _isDaysAgo(7),
                  onTap: () => _setDaysAgo(7),
                ),
                NocturnePill(
                  label: '30 days ago',
                  selected: _isDaysAgo(30),
                  onTap: () => _setDaysAgo(30),
                ),
                NocturnePill(
                  label: '60 days ago',
                  selected: _isDaysAgo(60),
                  onTap: () => _setDaysAgo(60),
                ),
              ],
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today_rounded, size: 18),
              label: Text('Start date: $formatted'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.of(context).pop(_selectedDate),
          icon: const Icon(Icons.radar_rounded),
          label: const Text('Start scanning'),
        ),
      ],
    );
  }
}
