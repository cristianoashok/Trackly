import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../models/job_application.dart';
import '../../state/trackly_controller.dart';
import 'status_pill.dart';

/// Modal details sheet showing timeline events, matched email subjects,
/// manual status override, and personal notes for one [JobApplication].
class JobDetailSheet extends StatefulWidget {
  final JobApplication job;
  final TracklyController controller;

  const JobDetailSheet({
    super.key,
    required this.job,
    required this.controller,
  });

  @override
  State<JobDetailSheet> createState() => _JobDetailSheetState();
}

class _JobDetailSheetState extends State<JobDetailSheet> {
  late TextEditingController _notesController;

  @override
  void initState() {
    super.initState();
    _notesController = TextEditingController(text: widget.job.personalNotes);
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final liveJob = widget.controller.data.jobs.firstWhere(
      (j) => j.id == widget.job.id,
      orElse: () => widget.job,
    );
    final dateFmt = DateFormat('MMM d, yyyy • h:mm a');

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          liveJob.company,
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          liveJob.role,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  StatusPill(status: liveJob.status),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Update Status',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: JobStatus.values.map((status) {
                  final isSelected = liveJob.status == status;
                  return ChoiceChip(
                    selected: isSelected,
                    label: Text(status.label),
                    avatar: Icon(status.icon, size: 16, color: status.color),
                    onSelected: isSelected
                        ? null
                        : (_) async {
                            await widget.controller.updateJobStatus(
                              jobId: liveJob.id,
                              newStatus: status,
                            );
                            if (mounted) setState(() {});
                          },
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              Text(
                'Timeline',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              if (liveJob.timeline.isEmpty)
                Text(
                  'No timeline events recorded yet.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                )
              else
                ...liveJob.timeline.reversed.map(
                  (event) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    elevation: 0,
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest
                        .withValues(alpha: 0.45),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(event.status.icon,
                              size: 18, color: event.status.color),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      event.status.label,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: event.status.color,
                                      ),
                                    ),
                                    Text(
                                      dateFmt.format(event.date),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                                if (event.note.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(event.note),
                                ],
                                if (event.emailSubject != null &&
                                    event.emailSubject!.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Email: ${event.emailSubject}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Text(
                'Personal Notes',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _notesController,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Add recruiter name, salary range, interview prep notes...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Delete Job?'),
                          content: Text(
                              'Remove ${liveJob.company} (${liveJob.role}) from Trackly?'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(false),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.of(ctx).pop(true),
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) {
                        await widget.controller.deleteJob(liveJob.id);
                        if (context.mounted) Navigator.of(context).pop();
                      }
                    },
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    label: const Text('Delete', style: TextStyle(color: Colors.red)),
                  ),
                  FilledButton.icon(
                    onPressed: () async {
                      await widget.controller.updatePersonalNotes(
                        jobId: liveJob.id,
                        personalNotes: _notesController.text,
                      );
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('Save Notes'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
