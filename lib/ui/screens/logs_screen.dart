import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../config/build_info.dart';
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

  Color _colorFor(AppLogEntry e) {
    if (e.level == 'ERROR' || e.level == 'WARN') return TracklyColors.test;
    switch (e.category) {
      case LogCategory.oauth:
        return TracklyColors.interview;
      case LogCategory.drive:
        return TracklyColors.applied;
      case LogCategory.gmail:
        return TracklyColors.rejected;
      case LogCategory.ai:
        return TracklyColors.success;
      case LogCategory.ui:
        return TracklyColors.test;
      case LogCategory.app:
        return TracklyColors.text2;
      case LogCategory.diag:
        return TracklyColors.text3;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppLogger.instance,
      builder: (context, _) {
        final all = AppLogger.instance.entries.reversed.toList();
        final filtered = _selectedCategory == null
            ? all
            : all.where((e) => e.category == _selectedCategory).toList();

        return TracklyBackdrop(
          child: Scaffold(
            backgroundColor: Colors.black,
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
                            showNocturneToast(
                                context, 'Copied all Trackly logs.');
                          }
                        },
                  icon: const Icon(Icons.copy_all_rounded),
                ),
                IconButton(
                  tooltip: 'Clear logs',
                  onPressed: all.isEmpty ? null : AppLogger.instance.clear,
                  icon: const Icon(Icons.delete_sweep_outlined),
                ),
                const SizedBox(width: 4),
              ],
            ),
            body: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Build $kBuildLabel · newest first · saved across restarts',
                          style: kMono.copyWith(fontSize: 11),
                        ),
                      ),
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                      child: Row(
                        children: [
                          NocturnePill(
                            selected: _selectedCategory == null,
                            label: 'All',
                            count: all.length,
                            onTap: () =>
                                setState(() => _selectedCategory = null),
                          ),
                          for (final cat in LogCategory.values) ...[
                            const SizedBox(width: 8),
                            NocturnePill(
                              selected: _selectedCategory == cat,
                              label: cat.label,
                              count:
                                  all.where((e) => e.category == cat).length,
                              onTap: () => setState(() {
                                _selectedCategory =
                                    _selectedCategory == cat ? null : cat;
                              }),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? const NocturneEmptyState(
                              icon: Icons.receipt_long_rounded,
                              title: 'No logs yet',
                              body: 'Diagnostic logs appear here as Trackly runs.',
                            )
                          : Container(
                              margin: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                              decoration: BoxDecoration(
                                color: TracklyColors.logPanel,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(color: TracklyColors.line),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(24),
                                child: ListView.builder(
                                  padding: const EdgeInsets.all(16),
                                  itemCount: filtered.length + 1,
                                  itemBuilder: (_, index) {
                                    if (index == filtered.length) {
                                      return const Align(
                                        alignment: Alignment.centerLeft,
                                        child: _BlinkingCaret(),
                                      );
                                    }
                                    final entry = filtered[index];
                                    return Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 6),
                                      child: SelectableText(
                                        entry.formatLine(),
                                        style: TextStyle(
                                          fontFamily: TracklyTheme.fontMono,
                                          fontSize: 12,
                                          height: 1.45,
                                          color: _colorFor(entry),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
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

class _BlinkingCaret extends StatefulWidget {
  const _BlinkingCaret();

  @override
  State<_BlinkingCaret> createState() => _BlinkingCaretState();
}

class _BlinkingCaretState extends State<_BlinkingCaret>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TracklyMotion.off(context)) {
      _c.value = 1;
    } else {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _c,
      child: Container(width: 8, height: 15, color: TracklyColors.success),
    );
  }
}
