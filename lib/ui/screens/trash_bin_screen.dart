import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/app_data.dart';
import '../../state/trackly_controller.dart';
import '../widgets/glass_surface.dart';
import '../widgets/nocturne_widgets.dart';
import '../theme/trackly_theme.dart';
import '../widgets/company_logo_avatar.dart';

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
          NocturneButton.danger(
            label: 'Delete all',
            height: 44,
            onPressed: () => Navigator.of(ctx).pop(true),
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
          NocturneButton.danger(
            label: 'Delete forever',
            height: 44,
            onPressed: () => Navigator.of(ctx).pop(true),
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
        const retention = TracklyCloudData.trashRetentionDays;

        return TracklyBackdrop(
          child: Scaffold(
            backgroundColor: Colors.black,
            appBar: FrostedAppBar(
              title: Text('Delete bin (${trashed.length})'),
              actions: [
                if (trashed.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: NocturneButton.danger(
                      label: 'Delete all',
                      icon: Icons.delete_sweep_outlined,
                      height: 38,
                      onPressed: _confirmEmptyBin,
                    ),
                  ),
              ],
            ),
            body: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: trashed.isEmpty
                    ? const NocturneEmptyState(
                        icon: Icons.delete_outline_rounded,
                        title: 'Delete bin is empty',
                        body:
                            'Deleted jobs stay here for 30 days so you can recover them.',
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
                        children: [
                          const Text(
                            'Deleted items stay here for 30 days before auto-deleting.',
                            style: TextStyle(
                                fontSize: 12.5, color: TracklyColors.text3),
                          ),
                          const SizedBox(height: 14),
                          for (var index = 0; index < trashed.length; index++)
                            Builder(builder: (context) {
                              final job = trashed[index];
                              final deletedAt = job.deletedAt ?? job.lastUpdated;
                              final elapsedDays =
                                  now.difference(deletedAt).inDays;
                              final daysLeft =
                                  (retention - elapsedDays).clamp(0, retention);
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: GlassEntrance(
                                  index: index,
                                  child: GlassSurface(
                                    borderRadius: TracklyTheme.cardRadius,
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Semantics(
                                              label:
                                                  '$daysLeft ${daysLeft == 1 ? 'day' : 'days'} left',
                                              child: CountdownRing(
                                                fraction: daysLeft / retention,
                                                daysLeft: daysLeft,
                                                child: CompanyLogoAvatar(
                                                  company: job.company,
                                                  domain: job.companyDomain,
                                                  accentColor:
                                                      TracklyColors.text3,
                                                  size: 38,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 14),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    job.company,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontFamily: TracklyTheme
                                                          .fontDisplay,
                                                      fontSize: 17,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: TracklyColors.text,
                                                    ),
                                                  ),
                                                  Text(
                                                    job.role,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 13,
                                                      color: TracklyColors.text2,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    '$daysLeft ${daysLeft == 1 ? 'day' : 'days'} left · deleted ${dateFmt.format(deletedAt)}',
                                                    style: kMono,
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            StatusTag(job.status),
                                          ],
                                        ),
                                        const SizedBox(height: 14),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: NocturneButton.glass(
                                                label: 'Recover',
                                                icon: Icons
                                                    .restore_from_trash_rounded,
                                                height: 42,
                                                expand: true,
                                                onPressed: () => widget
                                                    .controller
                                                    .restoreFromTrash(job.id),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: NocturneButton.danger(
                                                label: 'Delete',
                                                icon: Icons
                                                    .delete_forever_outlined,
                                                height: 42,
                                                expand: true,
                                                onPressed: () =>
                                                    _confirmPermanentDelete(
                                                  job.id,
                                                  job.company,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }),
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
