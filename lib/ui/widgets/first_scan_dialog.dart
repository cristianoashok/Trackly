import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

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

  @override
  Widget build(BuildContext context) {
    final formatted = DateFormat('MMM d, yyyy').format(_selectedDate);
    return AlertDialog(
      icon: const Icon(Icons.history_rounded, size: 32),
      title: const Text('When did you start applying?'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This is a one-time setup. Trackly will scan from this date through today, '
              'fingerprint every checked email, and from tomorrow onward only scan '
              'yesterday + today so it never repeats work.',
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  label: const Text('7 days ago'),
                  onPressed: () => _setDaysAgo(7),
                ),
                ActionChip(
                  label: const Text('30 days ago'),
                  onPressed: () => _setDaysAgo(30),
                ),
                ActionChip(
                  label: const Text('60 days ago'),
                  onPressed: () => _setDaysAgo(60),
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
          icon: const Icon(Icons.search_rounded),
          label: const Text('Start Scanning'),
        ),
      ],
    );
  }
}
