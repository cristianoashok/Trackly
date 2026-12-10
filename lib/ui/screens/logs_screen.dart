import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/app_logger.dart';
import '../widgets/glass_surface.dart';
import '../widgets/nocturne_widgets.dart';
import '../theme/trackly_theme.dart';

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
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: AppLogger.instance,
      builder: (context, _) {
        final all = AppLogger.instance.entries.reversed.toList();
        final filtered = _selectedCategory == null
            ? all
            : all.where((e) => e.category == _selectedCategory).toList();

        return TracklyBackdrop(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: FrostedAppBar(
              title: const Text('Diagnostic logs'),
              actions: [
                IconButton(
                  tooltip: 'Copy all logs',
                  onPressed: all.isEmpty
                      ? null
                      : () async {
                          await Clipboard.setData(
                            ClipboardData(
                              text: AppLogger.instance.exportAllText(),
                            ),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content:
                                    Text('Copied all Trackly logs to clipboard.'),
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
            body: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            NocturnePill(
                              selected: _selectedCategory == null,
                              label: 'All',
                              count: all.length,
                              onTap: () =>
                                  setState(() => _selectedCategory = null),
                            ),
                            const SizedBox(width: 8),
                            ...LogCategory.values.map((cat) {
                              final count =
                                  all.where((e) => e.category == cat).length;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: NocturnePill(
                                  selected: _selectedCategory == cat,
                                  label: cat.label,
                                  count: count,
                                  onTap: () => setState(() {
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
                          ? Center(
                              child: GlassSurface(
                                enableBlur: true,
                                borderRadius: 20,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 20,
                                ),
                                child: const Text(
                                  'No diagnostic logs captured yet.',
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (_, index) {
                                final entry = filtered[index];
                                final isError = entry.level == 'ERROR';
                                final isWarn = entry.level == 'WARN';
                                final tint = isError
                                    ? TracklyColors.rejected
                                    : isWarn
                                        ? TracklyColors.test
                                        : null;
                                final fg = isError
                                    ? (isDark
                                        ? TracklyColors.rejected
                                        : TracklyColors.rejected)
                                    : isWarn
                                        ? (isDark
                                            ? TracklyColors.test
                                            : TracklyColors.test)
                                        : Theme.of(context)
                                            .colorScheme
                                            .onSurface;
                                return GlassSurface(
                                  borderRadius: 12,
                                  tintColor: tint,
                                  padding: const EdgeInsets.all(12),
                                  child: SelectableText(
                                    entry.formatLine(),
                                    style: TextStyle(
                                      fontFamily: TracklyTheme.fontMono,
                                      fontSize: 12,
                                      height: 1.4,
                                      color: fg,
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
