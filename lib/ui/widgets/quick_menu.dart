import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../models/job_application.dart';
import '../../state/trackly_controller.dart';
import '../theme/trackly_theme.dart';
import 'company_logo_avatar.dart';
import 'job_detail_sheet.dart';
import 'nocturne_widgets.dart';

/// Opens the radial quick menu for [job]. Returns the chosen action key
/// ('priority', 'edit', 'merge', 'details', 'delete') or null if closed.
/// It is an overlay: closing it returns to whatever is underneath.
Future<String?> showQuickMenu(
  BuildContext context, {
  required JobApplication job,
  required bool canMerge,
  bool showDetails = true,
}) {
  return showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close menu',
    barrierColor: TracklyColors.scrimMenu,
    transitionDuration:
        TracklyMotion.d(context, TracklyTheme.standardDuration),
    pageBuilder: (ctx, _, _) => _QuickMenu(
      job: job,
      canMerge: canMerge,
      showDetails: showDetails,
    ),
    transitionBuilder: (ctx, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: TracklyTheme.smoothCurve),
      child: child,
    ),
  );
}

/// Runs a quick-menu action with the same controller calls as before.
/// [onDetails] opens the job detail (list only). [onDeleted] runs after a
/// confirmed delete (the detail screen uses it to close itself).
Future<void> runQuickAction(
  BuildContext context,
  TracklyController ctrl,
  JobApplication liveJob,
  String? action, {
  VoidCallback? onDetails,
  VoidCallback? onDeleted,
}) async {
  if (action == null || !context.mounted) return;
  switch (action) {
    case 'priority':
      await ctrl.toggleJobPriority(liveJob.id);
      break;
    case 'edit':
      final edited = await showEditJobDetailsDialog(context, liveJob);
      if (edited != null && context.mounted) {
        await ctrl.updateJobDetails(
          jobId: liveJob.id,
          company: edited.company,
          role: edited.role,
        );
      }
      break;
    case 'merge':
      final duplicate = await showMergeDuplicateDialog(
        context,
        primaryJob: liveJob,
        allJobs: ctrl.data.jobs,
      );
      if (duplicate != null && context.mounted) {
        await ctrl.mergeJobs(
          primaryJobId: liveJob.id,
          duplicateJobId: duplicate.id,
        );
      }
      break;
    case 'details':
      onDetails?.call();
      break;
    case 'delete':
      final confirmed = await confirmMoveToBin(context, liveJob);
      if (confirmed == true) {
        await ctrl.deleteJob(liveJob.id);
        onDeleted?.call();
      }
      break;
  }
}

Future<bool?> confirmMoveToBin(BuildContext context, JobApplication job) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Move to Delete Bin?'),
      content: Text(
        'Move ${job.company} (${job.role}) to Delete Bin? '
        'You can recover it within 30 days before it auto-deletes.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        NocturneButton.danger(
          label: 'Move to Bin',
          height: 44,
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ],
    ),
  );
}

class _QuickItem {
  final String key;
  final String label;
  final IconData icon;
  final bool danger;
  final bool starred;

  const _QuickItem(this.key, this.label, this.icon,
      {this.danger = false, this.starred = false});
}

class _QuickMenu extends StatefulWidget {
  final JobApplication job;
  final bool canMerge;
  final bool showDetails;

  const _QuickMenu({
    required this.job,
    required this.canMerge,
    required this.showDetails,
  });

  @override
  State<_QuickMenu> createState() => _QuickMenuState();
}

class _QuickMenuState extends State<_QuickMenu>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 550 + 55 * 5),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TracklyMotion.off(context)) {
      _c.value = 1;
    } else if (_c.value == 0) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    final items = <_QuickItem>[
      _QuickItem(
        'priority',
        job.isPriority ? 'Unstar' : 'Priority',
        job.isPriority ? Icons.star_rounded : Icons.star_outline_rounded,
        starred: job.isPriority,
      ),
      const _QuickItem('edit', 'Edit', Icons.edit_outlined),
      if (widget.canMerge)
        const _QuickItem('merge', 'Merge', Icons.merge_type_rounded),
      if (widget.showDetails)
        const _QuickItem('details', 'Details', Icons.timeline_rounded),
      const _QuickItem('delete', 'Bin', Icons.delete_outline, danger: true),
    ];

    const radius = 132.0;
    const startDeg = 185.0;
    const sweep = 170.0;
    final total = _c.duration!.inMilliseconds.toDouble();

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          Center(
            child: SizedBox(
              width: 2 * radius + 90,
              height: 2 * radius + 90,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CompanyLogoAvatar(
                        company: job.company,
                        domain: job.companyDomain,
                        accentColor: TracklyColors.text,
                        size: 64,
                      ),
                      const SizedBox(height: 10),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 200),
                        child: Text(
                          job.company,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: TracklyTheme.fontDisplay,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: TracklyColors.text,
                          ),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 200),
                        child: Text(
                          job.role,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            color: TracklyColors.text2,
                          ),
                        ),
                      ),
                    ],
                  ),
                  for (var i = 0; i < items.length; i++)
                    AnimatedBuilder(
                      animation: _c,
                      builder: (context, child) {
                        final begin = (i * 55) / total;
                        final end = (i * 55 + 550) / total;
                        final t = TracklyTheme.springCurve.transform(
                          ((_c.value - begin) / (end - begin))
                              .clamp(0.0, 1.0),
                        );
                        final n = items.length;
                        final deg = startDeg +
                            (n == 1 ? sweep / 2 : sweep * i / (n - 1));
                        final rad = deg * math.pi / 180;
                        final off = Offset(math.cos(rad), math.sin(rad)) *
                            radius *
                            t;
                        return Transform.translate(
                          offset: off,
                          child: Opacity(
                            opacity: t.clamp(0.0, 1.0),
                            child: child,
                          ),
                        );
                      },
                      child: _button(context, items[i]),
                    ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: MediaQuery.paddingOf(context).bottom + 40,
            child: Center(
              child: NocturneButton.glass(
                label: 'Close',
                icon: Icons.close_rounded,
                height: 46,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _button(BuildContext context, _QuickItem item) {
    final fg = item.danger
        ? TracklyColors.rejected
        : (item.starred ? TracklyColors.test : TracklyColors.text);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Keeps the circle centred on its arc point (label hangs below).
        const SizedBox(height: 18),
        NocturneTappable(
          onTap: () => Navigator.of(context).pop(item.key),
          semanticLabel: item.label,
          child: Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: item.danger
                  ? TracklyColors.tint(TracklyColors.rejected, 0.13)
                  : TracklyColors.surface2,
              shape: BoxShape.circle,
              border: Border.all(
                color: item.danger
                    ? TracklyColors.rejected.withValues(alpha: 0.4)
                    : TracklyColors.line2,
              ),
            ),
            child: Icon(item.icon, color: fg, size: 24),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          item.label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: item.danger ? TracklyColors.rejected : TracklyColors.text2,
          ),
        ),
      ],
    );
  }
}
