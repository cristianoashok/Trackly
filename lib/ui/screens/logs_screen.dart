import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/app_logger.dart';

/// In-app diagnostic log viewer allowing users to inspect, filter, and copy
/// deep Trackly logs directly on Android or Windows without USB debugging.
class LogsScreen extends StatefulWidget {
  const LogsScreen({super.key});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  LogCategory? _selectedCategory;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppLogger.instance,
      builder: (context, _) {
        final all = AppLogger.instance.entries.reversed.toList();
        final filtered = _selectedCategory == null
            ? all
            : all.where((e) => e.category == _selectedCategory).toList();

        return Scaffold(
          appBar: AppBar(
            title: const Text('Trackly Diagnostic Logs'),
            actions: [
              IconButton(
                tooltip: 'Copy all logs',
                onPressed: all.isEmpty
                    ? null
                    : () async {
                        await Clipboard.setData(
                          ClipboardData(text: AppLogger.instance.exportAllText()),
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Copied all Trackly logs to clipboard.'),
                            ),
                          );
                        }
                      },
                icon: const Icon(Icons.copy_all_rounded),
              ),
              IconButton(
                tooltip: 'Clear logs',
                onPressed: all.isEmpty ? null : AppLogger.instance.clear,
                icon: const Icon(Icons.delete_sweep_outlined),
              ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        selected: _selectedCategory == null,
                        label: Text('All (${all.length})'),
                        onSelected: (_) =>
                            setState(() => _selectedCategory = null),
                      ),
                      const SizedBox(width: 8),
                      ...LogCategory.values.map((cat) {
                        final count =
                            all.where((e) => e.category == cat).length;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            selected: _selectedCategory == cat,
                            label: Text('${cat.label} ($count)'),
                            onSelected: (_) => setState(() {
                              _selectedCategory =
                                  _selectedCategory == cat ? null : cat;
                            }),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text('No diagnostic logs captured yet.'),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (_, index) {
                          final entry = filtered[index];
                          final isError = entry.level == 'ERROR';
                          final isWarn = entry.level == 'WARN';
                          final bg = isError
                              ? Colors.red.withValues(alpha: 0.10)
                              : isWarn
                                  ? Colors.amber.withValues(alpha: 0.10)
                                  : Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest
                                      .withValues(alpha: 0.45);
                          final fg = isError
                              ? Colors.red.shade400
                              : isWarn
                                  ? Colors.amber.shade700
                                  : Theme.of(context).colorScheme.onSurface;
                          return Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: SelectableText(
                              entry.formatLine(),
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                color: fg,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
