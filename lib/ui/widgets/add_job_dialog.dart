import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../models/job_application.dart';

class ManualJobInput {
  final String company;
  final String role;
  final JobStatus status;
  final DateTime appliedDate;
  final String note;

  const ManualJobInput({
    required this.company,
    required this.role,
    required this.status,
    required this.appliedDate,
    required this.note,
  });
}

/// Dialog for manually adding a job application (e.g. applied in person or
/// without an email confirmation).
class AddJobDialog extends StatefulWidget {
  const AddJobDialog({super.key});

  @override
  State<AddJobDialog> createState() => _AddJobDialogState();
}

class _AddJobDialogState extends State<AddJobDialog> {
  final _formKey = GlobalKey<FormState>();
  final _companyController = TextEditingController();
  final _roleController = TextEditingController();
  final _noteController = TextEditingController();
  JobStatus _status = JobStatus.applied;
  DateTime _appliedDate = DateTime.now();

  @override
  void dispose() {
    _companyController.dispose();
    _roleController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _appliedDate,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
    );
    if (picked != null) {
      setState(() => _appliedDate = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Job Application'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _companyController,
                  decoration: const InputDecoration(
                    labelText: 'Company Name *',
                    hintText: 'e.g. Stripe',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter company name' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _roleController,
                  decoration: const InputDecoration(
                    labelText: 'Job Title / Role',
                    hintText: 'e.g. Operations Specialist',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<JobStatus>(
                  initialValue: _status,
                  decoration: const InputDecoration(
                    labelText: 'Current Status',
                    border: OutlineInputBorder(),
                  ),
                  items: JobStatus.values
                      .map((s) => DropdownMenuItem(
                            value: s,
                            child: Text(s.label),
                          ))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _status = val);
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickDate,
                        icon: const Icon(Icons.calendar_today_rounded, size: 18),
                        label: Text(
                          'Applied: ${DateFormat('MMM d, yyyy').format(_appliedDate)}',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _noteController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Note (Optional)',
                    hintText: 'e.g. Applied via company career page',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.of(context).pop(
                ManualJobInput(
                  company: _companyController.text,
                  role: _roleController.text,
                  status: _status,
                  appliedDate: _appliedDate,
                  note: _noteController.text,
                ),
              );
            }
          },
          child: const Text('Add Job'),
        ),
      ],
    );
  }
}
