import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_oauth_config.dart';
import '../../models/ai_provider.dart';
import '../../services/app_logger.dart';
import '../../state/trackly_controller.dart';
import '../widgets/glass_surface.dart';
import 'logs_screen.dart';
import 'trash_bin_screen.dart';
import '../theme/trackly_theme.dart';
import '../widgets/nocturne_widgets.dart';
import 'tab_nav.dart';

/// Settings screen for 1-click Google Sign-In, user-chosen AI models with
/// write-only API key entry, rolling scan memory, and deep diagnostic logs.
class SettingsScreen extends StatefulWidget {
  final TracklyController controller;

  const SettingsScreen({super.key, required this.controller});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _apiKeyController;
  late TextEditingController _copilotEndpointController;
  bool _obscureApiKey = true;
  bool _isReplacingApiKey = false;

  @override
  void initState() {
    super.initState();
    _apiKeyController = TextEditingController();
    _copilotEndpointController =
        TextEditingController(text: widget.controller.copilotEndpoint);
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _copilotEndpointController.dispose();
    super.dispose();
  }

  void _onProviderChanged(AiProviderType? provider) async {
    if (provider == null) return;
    await widget.controller.setAiProvider(provider);
    setState(() {
      _apiKeyController.clear();
      _isReplacingApiKey = false;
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

  Future<void> _showDeveloperOAuthImportDialog(TracklyController ctrl) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final rawJson = await showDialog<String>(
      context: context,
      builder: (_) => const _ImportOAuthJsonDialog(),
    );
    if (rawJson == null || !mounted) return;
    try {
      await ctrl.importGoogleOAuthJson(rawJson);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Google Sign-In configured. Tap Sign in with Google.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Invalid OAuth JSON: $e')),
      );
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

        final isDark = Theme.of(context).brightness == Brightness.dark;
        final disableAnimations = MediaQuery.disableAnimationsOf(context);

        return TracklyBackdrop(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            bottomNavigationBar: NocturneDock(
              current: 2,
              onSelect: (i) => goToTab(context, widget.controller, from: 2, to: i),
            ),
            appBar: const FrostedAppBar(
              title: Text('Settings'),
            ),
            body: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 740),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  children: [
                    AnimatedSize(
                      duration: disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child: Column(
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
                        ],
                      ),
                    ),
                    _buildSetupChecklistCard(ctrl),
                    const SizedBox(height: 22),
                    _sectionHeader(context, 'Account & AI', isDark: isDark),
                    const SizedBox(height: 10),
                    _buildGoogleAccountCard(ctrl),
                    const SizedBox(height: 12),
                    _buildAiProviderCard(ctrl, selectedProvider),
                    const SizedBox(height: 24),
                    _sectionHeader(context, 'Scanning & Schedule', isDark: isDark),
                    const SizedBox(height: 10),
                    _buildAutoScanCard(ctrl),
                    const SizedBox(height: 12),
                    _buildFingerprintMemoryCard(ctrl, dateFmt),
                    const SizedBox(height: 24),
                    _sectionHeader(context, 'Data, Logs & Privacy', isDark: isDark),
                    const SizedBox(height: 10),
                    _buildTrashBinCard(ctrl),
                    const SizedBox(height: 12),
                    _buildDeepLogsCard(ctrl),
                    const SizedBox(height: 12),
                    _buildPrivacyAndLegalCard(),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _sectionHeader(
    BuildContext context,
    String title, {
    required bool isDark,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
              fontFamily: TracklyTheme.fontMono,
              fontSize: 11.5,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w500,
              color: TracklyColors.text3,
            ),
      ),
    );
  }

  Future<void> _confirmRemoveDriveData(TracklyController ctrl) async {
    var alsoClearLocal = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Remove Saved Drive Data?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This permanently deletes Trackly\'s synced backup file '
                '(trackly_data.json) from your Google Drive.',
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'Also clear jobs & scan memory on this device',
                  style: TextStyle(fontSize: 13.5),
                ),
                value: alsoClearLocal,
                onChanged: (v) =>
                    setDialogState(() => alsoClearLocal = v ?? false),
              ),
            ],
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
              child: const Text('Remove from Drive'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await ctrl.removeSavedDriveData(clearLocalCopy: alsoClearLocal);
    }
  }

  Widget _buildSetupChecklistCard(TracklyController ctrl) {
    final googleDone = ctrl.user != null;
    final aiDone = !ctrl.selectedProvider.requiresApiKey ||
        ctrl.activeApiKey.trim().isNotEmpty;

    return GlassSurface(
      borderRadius: 18,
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
            label: aiDone ? '2. AI Reader Ready' : '2. AI Model / Key',
            done: aiDone,
          ),
        ],
      ),
    );
  }

  Widget _stepChip({required String label, required bool done}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = done
        ? (isDark ? TracklyColors.offer : TracklyColors.offer)
        : (isDark ? TracklyColors.test : TracklyColors.test);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.32)),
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
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
                color: color,
              ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isError
        ? (isDark ? TracklyColors.rejected : TracklyColors.rejected)
        : (isDark ? TracklyColors.offer : TracklyColors.offer);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassSurface(
        borderRadius: 18,
        tintColor: isError ? TracklyColors.rejected : TracklyColors.offer,
        borderColor: color.withValues(alpha: 0.30),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_outline,
              color: color,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: color, fontWeight: FontWeight.w500),
              ),
            ),
            IconButton(
              icon: Icon(Icons.close_rounded, size: 18, color: color),
              onPressed: onDismiss,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGoogleAccountCard(TracklyController ctrl) {
    final isSignedIn = ctrl.user != null;
    final hasOAuth = ctrl.hasAppOAuthConfigured;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GlassSurface(
      borderRadius: TracklyTheme.cardRadius,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.account_circle_rounded,
                size: 20,
                color: TracklyColors.text2,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Google Account (Gmail + Drive Sync)',
                  style: const TextStyle(
                    fontFamily: TracklyTheme.fontDisplay,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: TracklyColors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (isSignedIn) ...[
            GlassSurface(
              borderRadius: 14,
              tintColor: TracklyColors.offer,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(
                    Icons.verified_user_rounded,
                    color: isDark ? TracklyColors.offer : TracklyColors.offer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ctrl.user!.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          ctrl.user!.email,
                          style: TextStyle(
                            fontSize: 13,
                            color:
                                TracklyColors.text2,
                          ),
                        ),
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
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed:
                  ctrl.isSyncing ? null : () => _confirmRemoveDriveData(ctrl),
              icon: const Icon(Icons.cloud_off_outlined, color: TracklyColors.rejected, size: 18),
              label: const Text(
                'Remove Saved Drive Data',
                style: TextStyle(color: TracklyColors.rejected),
              ),
            ),
          ] else if (hasOAuth) ...[
            Text(
              'Sign in once to read job updates and auto-sync your tracker with Google Drive.',
              style: TextStyle(
                color: TracklyColors.text2,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: ctrl.isSigningIn ? null : ctrl.signInWithGoogle,
              icon: ctrl.isSigningIn
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.login_rounded),
              label: const Text('Sign in with Google'),
            ),
          ] else ...[
            Text(
              'Local build without bundled Sign-In. Build with secrets/dart_defines.json or load OAuth JSON once.',
              style: TextStyle(
                color: TracklyColors.text2,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _showDeveloperOAuthImportDialog(ctrl),
              icon: const Icon(Icons.file_upload_outlined),
              label: const Text('Load OAuth Config JSON'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAiProviderCard(
    TracklyController ctrl,
    AiProviderType selectedProvider,
  ) {
    final hasSavedKey = ctrl.activeApiKey.trim().isNotEmpty;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return GlassSurface(
      borderRadius: TracklyTheme.cardRadius,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 20,
                color: TracklyColors.text2,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'AI Email Reader',
                  style: const TextStyle(
                    fontFamily: TracklyTheme.fontDisplay,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: TracklyColors.text,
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
              labelText: 'AI Model / Provider',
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
                            ? TracklyColors.offer.withValues(alpha: 0.14)
                            : Colors.grey.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        provider.badgeLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: provider.isActiveForScanning
                              ? (isDark
                                  ? TracklyColors.offer
                                  : TracklyColors.offer)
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
                  color: TracklyColors.text2,
                ),
          ),
          AnimatedSize(
            duration: disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: selectedProvider.requiresApiKey
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 12),
                      if (hasSavedKey && !_isReplacingApiKey)
                        GlassSurface(
                          borderRadius: 14,
                          tintColor: TracklyColors.offer,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.key_rounded,
                                color: isDark
                                    ? TracklyColors.offer
                                    : TracklyColors.offer,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${selectedProvider.displayName} API Key Saved ✓',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? TracklyColors.offer
                                        : TracklyColors.offer,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  setState(() {
                                    _apiKeyController.clear();
                                    _obscureApiKey = true;
                                    _isReplacingApiKey = true;
                                  });
                                },
                                child: const Text('Replace'),
                              ),
                              TextButton(
                                onPressed: () async {
                                  await ctrl.clearApiKey(selectedProvider);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          '${selectedProvider.displayName} API key removed.',
                                        ),
                                      ),
                                    );
                                  }
                                },
                                child: const Text('Remove'),
                              ),
                            ],
                          ),
                        )
                      else
                        _buildApiKeyEditor(
                          ctrl,
                          selectedProvider,
                          showCancel: hasSavedKey,
                        ),
                      if (selectedProvider == AiProviderType.copilot) ...[
                        const SizedBox(height: 10),
                        Builder(
                          builder: (_) {
                            if (_copilotEndpointController.text
                                    .trim()
                                    .isEmpty &&
                                ctrl.copilotEndpoint.isNotEmpty) {
                              _copilotEndpointController.text =
                                  ctrl.copilotEndpoint;
                            }
                            return TextField(
                              controller: _copilotEndpointController,
                              autocorrect: false,
                              enableSuggestions: false,
                              decoration: const InputDecoration(
                                labelText: 'Copilot / GitHub Models Endpoint',
                                hintText:
                                    'https://models.github.ai/inference/chat/completions',
                              ),
                            );
                          },
                        ),
                        if (hasSavedKey && !_isReplacingApiKey) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                await ctrl.saveCopilotEndpoint(
                                  _copilotEndpointController.text,
                                );
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Copilot endpoint updated.'),
                                    ),
                                  );
                                }
                              },
                              icon: const Icon(Icons.link_rounded, size: 18),
                              label: const Text('Save Endpoint'),
                            ),
                          ),
                        ],
                      ],
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildApiKeyEditor(
    TracklyController ctrl,
    AiProviderType selectedProvider, {
    required bool showCancel,
  }) {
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
            hintText: selectedProvider.apiKeyHint,
            suffixIcon: IconButton(
              icon: Icon(
                _obscureApiKey ? Icons.visibility : Icons.visibility_off,
              ),
              onPressed: () =>
                  setState(() => _obscureApiKey = !_obscureApiKey),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () async {
                final keyText = _apiKeyController.text.trim();
                if (keyText.isEmpty) return;
                await ctrl.saveApiKey(selectedProvider, keyText);
                if (selectedProvider == AiProviderType.copilot) {
                  await ctrl.saveCopilotEndpoint(
                    _copilotEndpointController.text,
                  );
                }
                if (mounted) {
                  setState(() {
                    _apiKeyController.clear();
                    _isReplacingApiKey = false;
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '${selectedProvider.displayName} key saved on this device.',
                      ),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.key_rounded),
              label: const Text('Save API Key'),
            ),
            if (showCancel)
              TextButton(
                onPressed: () {
                  setState(() {
                    _apiKeyController.clear();
                    _isReplacingApiKey = false;
                  });
                },
                child: const Text('Cancel'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildAutoScanCard(TracklyController ctrl) {
    const presets = [5, 15, 30, 60, 120, 240];
    final currentMinutes = ctrl.autoScanIntervalMinutes;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return GlassSurface(
      borderRadius: TracklyTheme.cardRadius,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.schedule_rounded,
                size: 20,
                color: TracklyColors.text2,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Auto-Scan Schedule',
                  style: const TextStyle(
                    fontFamily: TracklyTheme.fontDisplay,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: TracklyColors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Auto-scan inbox & sync Drive'),
            subtitle: Text(
              ctrl.autoScanEnabled
                  ? 'Every $currentMinutes min (plus Android background alerts every >=15m).'
                  : 'Off — runs only when you tap Scan.',
              style: TextStyle(
                color: TracklyColors.text2,
              ),
            ),
            value: ctrl.autoScanEnabled,
            onChanged: (enabled) => ctrl.setAutoScan(enabled: enabled),
          ),
          AnimatedSize(
            duration: disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: ctrl.autoScanEnabled
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 10),
                      const Text(
                        'Scan interval',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ...presets.map((mins) {
                            final selected = currentMinutes == mins;
                            final label = mins >= 60 && mins % 60 == 0
                                ? '${mins ~/ 60} h'
                                : '$mins min';
                            return NocturnePill(
                              selected: selected,
                              label: label,
                              onTap: () =>
                                  ctrl.setAutoScan(intervalMinutes: mins),
                            );
                          }),
                          NocturnePill(
                            selected: !presets.contains(currentMinutes),
                            label: presets.contains(currentMinutes)
                                ? 'Custom'
                                : 'Custom · $currentMinutes min',
                            onTap: () async {
                              final mins = await showDialog<int>(
                                context: context,
                                builder: (_) => _CustomMinutesDialog(
                                  initialMinutes: currentMinutes,
                                ),
                              );
                              if (mins != null) {
                                await ctrl.setAutoScan(intervalMinutes: mins);
                              }
                            },
                          ),
                        ],
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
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

    return GlassSurface(
      borderRadius: TracklyTheme.cardRadius,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.fingerprint_rounded,
                size: 20,
                color: TracklyColors.text2,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Rolling Scan Window & Fingerprints',
                  style: const TextStyle(
                    fontFamily: TracklyTheme.fontDisplay,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: TracklyColors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _infoRow(
            'Job Search Start Date',
            startDate == null
                ? 'Not set (asks on first scan)'
                : dateFmt.format(startDate),
          ),
          _infoRow(
            'Last Completed Scan',
            lastScanDate == null
                ? 'Never scanned yet'
                : dateFmt.format(lastScanDate),
          ),
          _infoRow(
            'Next Scan Window Starts',
            nextWindowStart == null
                ? 'Uses Start Date on first scan'
                : '${dateFmt.format(nextWindowStart)} -> Today',
          ),
          _infoRow(
            'Fingerprinted Emails Remembered',
            '$fingerprintCount emails',
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: _pickStartDate,
                icon: const Icon(Icons.edit_calendar_rounded, size: 18),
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
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Reset Fingerprints'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTrashBinCard(TracklyController ctrl) {
    final trashCount = ctrl.data.trashedJobs.length;
    return GlassSurface(
      borderRadius: TracklyTheme.cardRadius,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.delete_outline_rounded,
                size: 20,
                color: TracklyColors.text2,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Delete Bin (30-Day Recovery)',
                  style: const TextStyle(
                    fontFamily: TracklyTheme.fontDisplay,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: TracklyColors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            trashCount == 0
                ? 'Empty • Deleted items stay recoverable for 30 days.'
                : '$trashCount deleted ${trashCount == 1 ? 'job' : 'jobs'} waiting in the bin.',
            style: TextStyle(
              color: TracklyColors.text2,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.of(context).push(
                TracklyPageRoute(
                  builder: (_) => TrashBinScreen(controller: ctrl),
                ),
              );
            },
            icon: const Icon(Icons.auto_delete_outlined, size: 18),
            label: Text('Open Delete Bin ($trashCount)'),
          ),
        ],
      ),
    );
  }

  Widget _buildDeepLogsCard(TracklyController ctrl) {
    return AnimatedBuilder(
      animation: AppLogger.instance,
      builder: (context, _) {
        final count = AppLogger.instance.entries.length;
        return GlassSurface(
          borderRadius: TracklyTheme.cardRadius,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.bug_report_outlined,
                    size: 20,
                    color: TracklyColors.text2,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Deep Diagnostic Logs',
                      style: const TextStyle(
                    fontFamily: TracklyTheme.fontDisplay,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: TracklyColors.text,
                  ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Masked in-app logs for OAuth, Drive, Gmail, and AI.',
                style: TextStyle(
                  color: TracklyColors.text2,
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Deep Verbose Logging'),
                value: AppLogger.instance.deepLoggingEnabled,
                onChanged: ctrl.setDeepLoggingEnabled,
              ),
              const SizedBox(height: 4),
              FilledButton.tonalIcon(
                onPressed: () {
                  Navigator.of(context).push(
                    TracklyPageRoute(
                      builder: (_) => const LogsScreen(),
                    ),
                  );
                },
                icon: const Icon(Icons.receipt_long_rounded, size: 18),
                label: Text('View / Copy Logs ($count)'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPrivacyAndLegalCard() {
    final privacyUrl = AppOAuthConfig.privacyPolicyUrl.trim();
    final termsUrl = AppOAuthConfig.termsOfServiceUrl.trim();

    Future<void> openExternalOrInfo(String url, String fallbackTitle) async {
      final parsed = Uri.tryParse(url);
      if (parsed != null && parsed.scheme == 'https') {
        final ok = await launchUrl(parsed, mode: LaunchMode.externalApplication);
        if (ok) return;
      }
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(fallbackTitle),
          content: const SingleChildScrollView(
            child: Text(
              'Trackly requests read-only Gmail access (gmail.readonly) strictly to '
              'detect job application updates and drive.file strictly to sync your own '
              'trackly_data.json tracker file.\n\n'
              'Your emails and job history are stored only on your device and in your '
              'personal Google Drive—never sold or used for ads or model training, in '
              'compliance with the Google API Services User Data Policy (Limited Use).\n\n'
              'You can Sign Out in Settings or revoke access anytime at '
              'myaccount.google.com/permissions.',
              style: TextStyle(fontSize: 13.5, height: 1.45),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    }

    return GlassSurface(
      borderRadius: TracklyTheme.cardRadius,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.privacy_tip_outlined,
                size: 20,
                color: TracklyColors.text2,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Privacy, Permissions & Terms',
                  style: const TextStyle(
                    fontFamily: TracklyTheme.fontDisplay,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: TracklyColors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Read-only Gmail access and private Drive backup (trackly_data.json) only.',
            style: TextStyle(
              color: TracklyColors.text2,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () =>
                    openExternalOrInfo(privacyUrl, 'Trackly Privacy Policy'),
                icon: const Icon(Icons.policy_outlined, size: 18),
                label: const Text('Privacy Policy'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    openExternalOrInfo(termsUrl, 'Trackly Terms of Service'),
                icon: const Icon(Icons.description_outlined, size: 18),
                label: const Text('Terms of Service'),
              ),
            ],
          ),
        ],
      ),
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

class _ImportOAuthJsonDialog extends StatefulWidget {
  const _ImportOAuthJsonDialog();

  @override
  State<_ImportOAuthJsonDialog> createState() => _ImportOAuthJsonDialogState();
}

class _ImportOAuthJsonDialogState extends State<_ImportOAuthJsonDialog> {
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
      setState(() => _parseError = 'Paste the OAuth JSON first.');
      return;
    }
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
      setState(() => _parseError = 'Please paste valid Google OAuth JSON.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Load Developer OAuth JSON'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste the contents of your downloaded Google OAuth JSON once. '
                'Credentials are stored privately and never shown again in Settings.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _inputController,
                maxLines: 6,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  hintText: '{"installed":{"client_id":"..."}}',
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
          child: const Text('Import & Hide'),
        ),
      ],
    );
  }
}

class _CustomMinutesDialog extends StatefulWidget {
  final int initialMinutes;

  const _CustomMinutesDialog({required this.initialMinutes});

  @override
  State<_CustomMinutesDialog> createState() => _CustomMinutesDialogState();
}

class _CustomMinutesDialogState extends State<_CustomMinutesDialog> {
  late final TextEditingController _minutesController;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _minutesController =
        TextEditingController(text: widget.initialMinutes.toString());
  }

  @override
  void dispose() {
    _minutesController.dispose();
    super.dispose();
  }

  void _save() {
    final parsed = int.tryParse(_minutesController.text.trim());
    if (parsed == null || parsed < 5 || parsed > 1440) {
      setState(() => _errorText = 'Enter a number between 5 and 1440 minutes.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Custom interval'),
      content: TextField(
        controller: _minutesController,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: 'Minutes (5 to 1440)',
          errorText: _errorText,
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
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
