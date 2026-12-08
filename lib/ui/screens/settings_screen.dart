import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../models/ai_provider.dart';
import '../../services/app_logger.dart';
import '../../state/trackly_controller.dart';
import 'logs_screen.dart';

/// Settings screen for Google Sign-In, Google Drive sync, AI API providers
/// (Gemini active + ChatGPT, Claude, Copilot listed), and rolling scan memory.
class SettingsScreen extends StatefulWidget {
  final TracklyController controller;

  const SettingsScreen({super.key, required this.controller});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _clientIdController;
  late TextEditingController _clientSecretController;
  late TextEditingController _apiKeyController;
  late TextEditingController _copilotEndpointController;
  bool _obscureApiKey = true;
  bool _obscureSecret = true;

  @override
  void initState() {
    super.initState();
    _clientIdController =
        TextEditingController(text: widget.controller.googleClientId);
    _clientSecretController =
        TextEditingController(text: widget.controller.googleClientSecret);
    _apiKeyController =
        TextEditingController(text: widget.controller.activeApiKey);
    _copilotEndpointController =
        TextEditingController(text: widget.controller.copilotEndpoint);
  }

  @override
  void dispose() {
    _clientIdController.dispose();
    _clientSecretController.dispose();
    _apiKeyController.dispose();
    _copilotEndpointController.dispose();
    super.dispose();
  }

  void _onProviderChanged(AiProviderType? provider) async {
    if (provider == null) return;
    await widget.controller.setAiProvider(provider);
    setState(() {
      _apiKeyController.text = widget.controller.apiKeys[provider] ?? '';
    });
  }

  Future<void> _pickStartDate() async {
    final now = DateTime.now();
    final initial = widget.controller.data.scanStartDate ??
        now.subtract(const Duration(days: 30));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
    );
    if (picked != null) {
      await widget.controller.setScanStartDate(picked);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Scan start date updated to ${DateFormat('MMM d, yyyy').format(picked)}.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final selectedProvider = ctrl.selectedProvider;
        final dateFmt = DateFormat('MMM d, yyyy');

        return Scaffold(
          appBar: AppBar(
            title: const Text('Trackly Settings'),
          ),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (ctrl.errorMessage != null)
                    _buildFeedbackBanner(
                      message: ctrl.errorMessage!,
                      isError: true,
                      onDismiss: ctrl.clearMessages,
                    ),
                  if (ctrl.statusMessage != null)
                    _buildFeedbackBanner(
                      message: ctrl.statusMessage!,
                      isError: false,
                      onDismiss: ctrl.clearMessages,
                    ),
                  _buildSetupChecklistCard(ctrl),
                  const SizedBox(height: 16),
                  _buildGoogleAccountCard(ctrl),
                  const SizedBox(height: 16),
                  _buildAiProviderCard(ctrl, selectedProvider),
                  const SizedBox(height: 16),
                  _buildDeviceTransferCard(ctrl),
                  const SizedBox(height: 16),
                  _buildFingerprintMemoryCard(ctrl, dateFmt),
                  const SizedBox(height: 16),
                  _buildDeepLogsCard(ctrl),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  String? _validateClientSecretHint(String raw) {
    final val = raw.trim();
    if (val.isEmpty) return null;
    if (val.startsWith('AIza')) {
      return 'That looks like a Gemini API key — paste GOCSPX-... here instead.';
    }
    if (val.endsWith('.apps.googleusercontent.com')) {
      return 'That looks like the Client ID — paste the Client Secret (GOCSPX-...) here.';
    }
    return null;
  }

  Future<void> _showImportSetupDialog(TracklyController ctrl) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final raw = await showDialog<String>(
      context: context,
      builder: (_) => const _ImportSetupDialog(),
    );

    if (raw == null || !mounted) return;
    try {
      final res = await ctrl.importSetupCode(raw);
      if (!mounted) return;
      setState(() {
        _clientIdController.text = ctrl.googleClientId;
        _clientSecretController.text = ctrl.googleClientSecret;
        _apiKeyController.text = ctrl.activeApiKey;
        _copilotEndpointController.text = ctrl.copilotEndpoint;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.importedAiKeys
                ? 'Imported Google + AI setup! Just tap Sign in with Google.'
                : 'Imported Google Client ID & Secret.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not import setup: $e')),
      );
    }
  }

  Widget _buildSetupChecklistCard(TracklyController ctrl) {
    final googleDone = ctrl.user != null;
    final aiDone = !ctrl.selectedProvider.requiresApiKey ||
        ctrl.activeApiKey.trim().isNotEmpty;

    return Card(
      elevation: 0,
      color: Theme.of(context)
          .colorScheme
          .surfaceContainerHighest
          .withValues(alpha: 0.45),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _stepChip(
              label: googleDone ? '1. Google Connected' : '1. Connect Google',
              done: googleDone,
            ),
            _stepChip(
              label: aiDone ? '2. AI Reader Ready' : '2. Add AI Key',
              done: aiDone,
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepChip({required String label, required bool done}) {
    final color = done ? Colors.green.shade700 : Colors.orange.shade800;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            done ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeedbackBanner({
    required String message,
    required bool isError,
    required VoidCallback onDismiss,
  }) {
    final color = isError ? Colors.red.shade800 : Colors.green.shade800;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: (isError ? Colors.red : Colors.green).withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_outline,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: TextStyle(color: color))),
          IconButton(
            icon: Icon(Icons.close, size: 18, color: color),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }

  Widget _buildGoogleAccountCard(TracklyController ctrl) {
    final hasCreds = ctrl.googleClientId.trim().isNotEmpty;
    final isSignedIn = ctrl.user != null;

    final credentialsSection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _clientIdController,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'Google OAuth Client ID (Desktop App)',
            hintText: 'xxxxxxxxxxxx-xxxxxxxxxxxxxxxx.apps.googleusercontent.com',
            border: const OutlineInputBorder(),
            errorText: _clientIdController.text.trim().isNotEmpty &&
                    !_clientIdController.text
                        .trim()
                        .endsWith('.apps.googleusercontent.com')
                ? 'Client ID should end with .apps.googleusercontent.com'
                : null,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _clientSecretController,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) => setState(() {}),
          obscureText: _obscureSecret,
          decoration: InputDecoration(
            labelText: 'Google OAuth Client Secret (starts with GOCSPX-)',
            border: const OutlineInputBorder(),
            errorText: _validateClientSecretHint(_clientSecretController.text),
            suffixIcon: IconButton(
              icon: Icon(
                _obscureSecret ? Icons.visibility : Icons.visibility_off,
              ),
              onPressed: () =>
                  setState(() => _obscureSecret = !_obscureSecret),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            OutlinedButton.icon(
              onPressed: () => _showImportSetupDialog(ctrl),
              icon: const Icon(Icons.file_upload_outlined),
              label: const Text('Import Google JSON'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                await ctrl.saveGoogleCredentials(
                  clientId: _clientIdController.text,
                  clientSecret: _clientSecretController.text,
                );
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Google OAuth ID saved.')),
                  );
                }
              },
              icon: const Icon(Icons.save_outlined),
              label: const Text('Save Client ID'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(
            'How to get your free Google Client ID (5-min setup)',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
          children: [
            Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                '1. Go to console.cloud.google.com and create a free project named "Trackly".\n'
                '2. Open "APIs & Services" -> "Library" and enable "Gmail API" and "Google Drive API".\n'
                '3. Open "OAuth consent screen" -> Choose "External" -> Add your own Gmail address under "Test Users" (no Google review needed!).\n'
                '4. Open "Credentials" -> "Create Credentials" -> "OAuth client ID" -> Choose "Desktop app".\n'
                '5. Import the downloaded JSON here (or paste Client ID & Secret). Use the exact same setup on Windows and Android!',
                style: TextStyle(fontSize: 13, height: 1.45),
              ),
            ),
          ],
        ),
      ],
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.account_circle_rounded, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Google Account (Gmail + Drive Sync)',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (isSignedIn) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.green.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.verified_user_rounded, color: Colors.green),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ctrl.user!.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(ctrl.user!.email),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: ctrl.signOut,
                      child: const Text('Sign Out'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text(
                  'OAuth Credentials (Configured ✓)',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                children: [
                  const SizedBox(height: 6),
                  credentialsSection,
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: ctrl.isSigningIn
                        ? null
                        : () async {
                            await ctrl.saveGoogleCredentials(
                              clientId: _clientIdController.text,
                              clientSecret: _clientSecretController.text,
                            );
                            await ctrl.signInWithGoogle();
                          },
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Reconnect Google Account'),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ] else ...[
              const Text(
                'Sign in with Google to scan Gmail (read-only) and sync your job list '
                'across Windows and Android using Google Drive.',
              ),
              const SizedBox(height: 12),
              if (hasCreds)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text(
                    'OAuth Credentials Loaded ✓ (tap to edit)',
                    style:
                        TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  children: [
                    const SizedBox(height: 6),
                    credentialsSection,
                  ],
                )
              else
                credentialsSection,
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (hasCreds)
                    OutlinedButton.icon(
                      onPressed: () => _showImportSetupDialog(ctrl),
                      icon: const Icon(Icons.file_upload_outlined),
                      label: const Text('Import Google JSON'),
                    ),
                  FilledButton.icon(
                    onPressed: ctrl.isSigningIn
                        ? null
                        : () async {
                            await ctrl.saveGoogleCredentials(
                              clientId: _clientIdController.text,
                              clientSecret: _clientSecretController.text,
                            );
                            await ctrl.signInWithGoogle();
                          },
                    icon: ctrl.isSigningIn
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.login_rounded),
                    label: const Text('Sign in with Google'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAiProviderCard(
    TracklyController ctrl,
    AiProviderType selectedProvider,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_awesome_rounded, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'AI Email Reader',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<AiProviderType>(
              initialValue: selectedProvider,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'AI Provider',
                border: OutlineInputBorder(),
              ),
              items: AiProviderType.values.map((provider) {
                return DropdownMenuItem(
                  value: provider,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          provider.displayName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: provider.isActiveForScanning
                              ? Colors.green.withValues(alpha: 0.14)
                              : Colors.grey.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          provider.badgeLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: provider.isActiveForScanning
                                ? Colors.green.shade800
                                : Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
              onChanged: _onProviderChanged,
            ),
            const SizedBox(height: 8),
            Text(
              selectedProvider.helperDescription,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            if (selectedProvider.requiresApiKey) ...[
              const SizedBox(height: 12),
              if (ctrl.activeApiKey.trim().isNotEmpty)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    '${selectedProvider.displayName} API Key Saved ✓ (tap to edit)',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.green,
                    ),
                  ),
                  children: [
                    const SizedBox(height: 6),
                    _buildApiKeyEditor(ctrl, selectedProvider),
                  ],
                )
              else
                _buildApiKeyEditor(ctrl, selectedProvider),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildApiKeyEditor(
    TracklyController ctrl,
    AiProviderType selectedProvider,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _apiKeyController,
          autocorrect: false,
          enableSuggestions: false,
          obscureText: _obscureApiKey,
          decoration: InputDecoration(
            labelText: '${selectedProvider.displayName} API Key',
            hintText: selectedProvider == AiProviderType.gemini
                ? 'Paste your Google AI Studio key'
                : 'Paste API key',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: Icon(
                _obscureApiKey ? Icons.visibility : Icons.visibility_off,
              ),
              onPressed: () =>
                  setState(() => _obscureApiKey = !_obscureApiKey),
            ),
          ),
        ),
        if (selectedProvider == AiProviderType.copilot) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _copilotEndpointController,
            decoration: const InputDecoration(
              labelText: 'Copilot / GitHub Models Endpoint',
              border: OutlineInputBorder(),
            ),
          ),
        ],
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () async {
            await ctrl.saveApiKey(
              selectedProvider,
              _apiKeyController.text,
            );
            if (selectedProvider == AiProviderType.copilot) {
              await ctrl.saveCopilotEndpoint(
                _copilotEndpointController.text,
              );
            }
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    '${selectedProvider.displayName} key saved locally.',
                  ),
                ),
              );
            }
          },
          icon: const Icon(Icons.key_rounded),
          label: const Text('Save API Key'),
        ),
      ],
    );
  }

  Widget _buildDeviceTransferCard(TracklyController ctrl) {
    final hasAnything =
        ctrl.googleClientId.trim().isNotEmpty || ctrl.activeApiKey.trim().isNotEmpty;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.devices_rounded, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Transfer Setup Between Devices',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Moving between your phone and Windows PC? Copy one setup code here '
              'and paste it on your other device instead of re-entering keys one by one. '
              'Keep this code private.',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: !hasAnything
                      ? null
                      : () async {
                          final code = ctrl.exportSetupCode();
                          await Clipboard.setData(ClipboardData(text: code));
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Setup code copied! Paste it on your other device.',
                                ),
                              ),
                            );
                          }
                        },
                  icon: const Icon(Icons.copy_rounded),
                  label: const Text('Copy Setup Code'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _showImportSetupDialog(ctrl),
                  icon: const Icon(Icons.paste_rounded),
                  label: const Text('Paste Setup Code'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFingerprintMemoryCard(
    TracklyController ctrl,
    DateFormat dateFmt,
  ) {
    final startDate = ctrl.data.scanStartDate;
    final lastScanDate = ctrl.data.lastScanDate;
    final nextWindowStart = ctrl.data.computeEffectiveQueryStartDate();
    final fingerprintCount = ctrl.data.fingerprints.length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.fingerprint_rounded, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Rolling Scan Window & Fingerprints',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _infoRow(
              'Job Search Start Date',
              startDate == null ? 'Not set (asks on first scan)' : dateFmt.format(startDate),
            ),
            _infoRow(
              'Last Completed Scan',
              lastScanDate == null ? 'Never scanned yet' : dateFmt.format(lastScanDate),
            ),
            _infoRow(
              'Next Scan Window Starts',
              nextWindowStart == null
                  ? 'Uses Start Date on first scan'
                  : '${dateFmt.format(nextWindowStart)} -> Today (skips fingerprinted)',
            ),
            _infoRow(
              'Fingerprinted Emails Remembered',
              '$fingerprintCount emails (synced across Windows & Android)',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: _pickStartDate,
                  icon: const Icon(Icons.edit_calendar_rounded),
                  label: const Text('Change Start Date'),
                ),
                TextButton.icon(
                  onPressed: fingerprintCount == 0
                      ? null
                      : () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Reset Scan Memory?'),
                              content: const Text(
                                'This keeps your job list, but clears remembered email fingerprints '
                                'so the next scan re-checks from your Start Date.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(ctx).pop(false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.of(ctx).pop(true),
                                  child: const Text('Reset'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await ctrl.resetScanMemory();
                          }
                        },
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Reset Fingerprints'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeepLogsCard(TracklyController ctrl) {
    return AnimatedBuilder(
      animation: AppLogger.instance,
      builder: (context, _) {
        final count = AppLogger.instance.entries.length;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.bug_report_outlined, size: 26),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Deep Diagnostic Logs',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Captures OAuth, Drive sync, Gmail, AI, and UI error details inside '
                  'the app (without needing a USB cable). Secrets and API keys are masked.',
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Deep Verbose Logging'),
                  value: AppLogger.instance.deepLoggingEnabled,
                  onChanged: ctrl.setDeepLoggingEnabled,
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const LogsScreen(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.receipt_long_rounded),
                      label: Text('View / Copy Logs ($count)'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(flex: 5, child: Text(value)),
        ],
      ),
    );
  }
}

class _ImportSetupDialog extends StatefulWidget {
  const _ImportSetupDialog();

  @override
  State<_ImportSetupDialog> createState() => _ImportSetupDialogState();
}

class _ImportSetupDialogState extends State<_ImportSetupDialog> {
  final _inputController = TextEditingController();
  String? _parseError;

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _inputController.text.trim();
    if (text.isEmpty) {
      setState(() => _parseError = 'Paste your Setup Code or Google JSON first.');
      return;
    }
    if (!text.startsWith('TRACKLY_SETUP_V1:')) {
      try {
        final decoded = jsonDecode(text) as Map<String, dynamic>;
        final section = (decoded['installed'] ?? decoded['web'] ?? decoded)
            as Map<String, dynamic>;
        final id = (section['client_id'] as String? ?? '').trim();
        if (id.isEmpty) {
          setState(() => _parseError = 'Could not find "client_id" in JSON.');
          return;
        }
      } catch (_) {
        setState(() {
          _parseError =
              'Paste either a TRACKLY_SETUP_V1:... code or your downloaded Google JSON.';
        });
        return;
      }
    }
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Import Setup or Google JSON'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste either a Trackly Setup Code (from your other device) or the '
                'contents of your downloaded Google OAuth JSON file.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _inputController,
                maxLines: 6,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  hintText:
                      'TRACKLY_SETUP_V1:... or {"installed":{"client_id":"..."}}',
                  border: const OutlineInputBorder(),
                  errorText: _parseError,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            FocusManager.instance.primaryFocus?.unfocus();
            Navigator.of(context).pop();
          },
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Import & Save'),
        ),
      ],
    );
  }
}
