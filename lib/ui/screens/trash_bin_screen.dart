import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/app_data.dart';
import '../../state/trackly_controller.dart';
import '../widgets/glass_surface.dart';
import '../widgets/status_pill.dart';
import '../theme/trackly_theme.dart';

/// Displays deleted job applications kept for 30 days so users can recover
/// individual items, permanently delete one item, or empty the entire Delete Bin.
class TrashBinScreen extends StatefulWidget {
  final TracklyController controller;

  const TrashBinScreen({super.key, required this.controller});

  @override
  State<TrashBinScreen> createState() => _TrashBinScreenState();
}

class _TrashBinScreenState extends State<TrashBinScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.controller.purgeExpiredTrashNow();
      }
    });
  }

  Future<void> _confirmEmptyBin() async {
    final count = widget.controller.data.trashedJobs.length;
    if (count == 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Empty Delete Bin?'),
        content: Text(
          'Permanently delete all $count item(s)? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete All'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.controller.emptyTrash();
    }
  }

  Future<void> _confirmPermanentDelete(String jobId, String company) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Forever?'),
        content: Text(
          'Permanently delete $company from the Delete Bin? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete Forever'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.controller.permanentlyDeleteFromTrash(jobId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final trashed = widget.controller.data.trashedJobs;
        final now = DateTime.now();
        final dateFmt = DateFormat('MMM d, yyyy');

        return TracklyBackdrop(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: FrostedAppBar(
              title: Text('Delete Bin (${trashed.length})'),
              actions: [
                if (trashed.isNotEmpty)
                  TextButton.icon(
                    onPressed: _confirmEmptyBin,
                    icon: const Icon(Icons.delete_sweep_outlined,
                        color: TracklyColors.rejected),
                    label: const Text(
                      'Delete All',
                      style: TextStyle(color: TracklyColors.rejected),
                    ),
                  ),
              ],
            ),
            body: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                      child: GlassSurface(
                        enableBlur: true,
                        borderRadius: 14,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.auto_delete_outlined, size: 18),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Deleted items stay here for 30 days before auto-deleting. Recover or delete them anytime.',
                                style: TextStyle(fontSize: 12.5, height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: trashed.isEmpty
                          ? Center(
                              child: GlassSurface(
                                enableBlur: true,
                                borderRadius: 22,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 28,
                                  vertical: 26,
                                ),
                                child: const Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.delete_outline_rounded, size: 46),
                                    SizedBox(height: 10),
                                    Text('Delete Bin is empty.'),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                              itemCount: trashed.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (_, index) {
                                final job = trashed[index];
                                final deletedAt =
                                    job.deletedAt ?? job.lastUpdated;
                                final elapsedDays =
                                    now.difference(deletedAt).inDays;
                                final daysLeft = (TracklyCloudData
                                            .trashRetentionDays -
                                        elapsedDays)
                                    .clamp(0, TracklyCloudData.trashRetentionDays);

                                return GlassEntrance(
                                  index: index,
                                  child: GlassSurface(
                                    borderRadius: 18,
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    job.company,
                                                    style: const TextStyle(
                                                      fontSize: 16,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    job.role,
                                                    style: TextStyle(
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .onSurfaceVariant,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            StatusPill(status: job.status),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          'Deleted ${dateFmt.format(deletedAt)} • Auto-deletes in $daysLeft ${daysLeft == 1 ? 'day' : 'days'}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                        const SizedBox(height: 12),
                                        Wrap(
                                          spacing: 10,
                                          runSpacing: 8,
                                          children: [
                                            FilledButton.tonalIcon(
                                              onPressed: () => widget.controller
                                                  .restoreFromTrash(job.id),
                                              icon: const Icon(
                                                Icons.restore_from_trash_rounded,
                                                size: 18,
                                              ),
                                              label: const Text('Recover'),
                                            ),
                                            TextButton.icon(
                                              onPressed: () =>
                                                  _confirmPermanentDelete(
                                                job.id,
                                                job.company,
                                              ),
                                              icon: const Icon(
                                                Icons.delete_forever_outlined,
                                                size: 18,
                                                color: TracklyColors.rejected,
                                              ),
                                              label: const Text(
                                                'Delete Forever',
                                                style:
                                                    TextStyle(color: TracklyColors.rejected),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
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
