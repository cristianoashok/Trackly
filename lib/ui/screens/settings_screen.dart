import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_oauth_config.dart';
import '../../models/ai_provider.dart';
import '../../services/app_logger.dart';
import '../../state/trackly_controller.dart';
import '../theme/trackly_theme.dart';
import '../widgets/glass_surface.dart';
import '../widgets/nocturne_widgets.dart';
import '../widgets/provider_cards.dart';
import 'logs_screen.dart';
import 'tab_nav.dart';
import 'trash_bin_screen.dart';

/// Settings (Nocturne bento): account, AI reader, auto-scan with inline custom
/// interval, scan memory, logging, calm mode, bin and legal. Same controller
/// calls as before.
class SettingsScreen extends StatefulWidget {
  final TracklyController controller;

  const SettingsScreen({super.key, required this.controller});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _apiKeyController;
  late TextEditingController _copilotEndpointController;
  final _customController = TextEditingController();
  bool _obscureApiKey = true;
  bool _isReplacingApiKey = false;
  bool _customOpen = false;
  bool _customHours = false;
  String? _customError;

  static const _presets = [5, 15, 30, 60, 120, 240];
  static const _presetLabels = ['5m', '15m', '30m', '1h', '2h', '4h'];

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
    _customController.dispose();
    super.dispose();
  }

  void _toast(String msg, {bool error = false}) {
    if (mounted) showNocturneToast(context, msg, error: error);
  }

  Future<void> _onProviderChanged(AiProviderType? provider) async {
    if (provider == null) return;
    await widget.controller.setAiProvider(provider);
    if (!mounted) return;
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
      _toast(
          'Scan start date updated to ${DateFormat('MMM d, yyyy').format(picked)}.');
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
      _toast('Google Sign-In configured. Tap Sign in with Google.');
    } catch (e) {
      _toast('Invalid OAuth JSON: $e', error: true);
    }
  }

  Future<void> _confirmRemoveDriveData(TracklyController ctrl) async {
    var alsoClearLocal = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Remove saved Drive data?'),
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
            NocturneButton.danger(
              label: 'Remove from Drive',
              height: 44,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await ctrl.removeSavedDriveData(clearLocalCopy: alsoClearLocal);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final dateFmt = DateFormat('MMM d, yyyy');

        return TracklyBackdrop(
          child: Scaffold(
            backgroundColor: Colors.black,
            extendBody: true,
            bottomNavigationBar: NocturneDock(
              current: 2,
              onSelect: (i) =>
                  goToTab(context, widget.controller, from: 2, to: i),
            ),
            body: SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 740),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 144),
                    children: [
                      const NocturneTitle('Settings'),
                      AnimatedSize(
                        duration: TracklyMotion.d(
                            context, TracklyTheme.standardDuration),
                        curve: TracklyTheme.smoothCurve,
                        child: Column(
                          children: [
                            if (ctrl.errorMessage != null)
                              _banner(ctrl.errorMessage!, true,
                                  ctrl.clearMessages),
                            if (ctrl.statusMessage != null)
                              _banner(ctrl.statusMessage!, false,
                                  ctrl.clearMessages),
                          ],
                        ),
                      ),
                      _sectionHeader('Account & AI'),
                      _accountTile(ctrl),
                      const SizedBox(height: 12),
                      _aiTile(ctrl),
                      _sectionHeader('Scanning'),
                      _autoScanTile(ctrl),
                      const SizedBox(height: 12),
                      _halfRow(
                        _searchStartTile(ctrl, dateFmt),
                        _fingerprintTile(ctrl),
                      ),
                      _sectionHeader('App'),
                      _loggingTile(ctrl),
                      const SizedBox(height: 12),
                      _calmTile(),
                      _sectionHeader('Data & privacy'),
                      _halfRow(_binTile(ctrl), _privacyTile()),
                      const SizedBox(height: 12),
                      _termsTile(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------ helpers

  Widget _sectionHeader(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
        child: NocturneOverline(title),
      );

  Widget _halfRow(Widget a, Widget b) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: a),
            const SizedBox(width: 12),
            Expanded(child: b),
          ],
        ),
      );

  Widget _tileTitle(String title, {String? subtitle}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: TracklyTheme.fontDisplay,
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: TracklyColors.text,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: const TextStyle(
                  fontSize: 13, height: 1.4, color: TracklyColors.text2),
            ),
          ],
        ],
      );

  Widget _banner(String message, bool isError, VoidCallback onDismiss) {
    final color = isError ? TracklyColors.rejected : TracklyColors.success;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassSurface(
        borderRadius: 18,
        borderColor: color.withValues(alpha: 0.35),
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        child: Row(
          children: [
            Icon(
              isError ? Icons.error_outline_rounded : Icons.check_circle_outline,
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
              tooltip: 'Dismiss',
              icon: Icon(Icons.close_rounded, size: 18, color: color),
              onPressed: onDismiss,
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------ account

  Widget _accountTile(TracklyController ctrl) {
    final user = ctrl.user;
    if (user == null) {
      final hasOAuth = ctrl.hasAppOAuthConfigured;
      return NocturneTile(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _tileTitle(
              'Google account',
              subtitle: hasOAuth
                  ? 'Sign in once to read job updates and auto-sync your tracker with Google Drive.'
                  : 'Local build without bundled Sign-In. Build with secrets/dart_defines.json or load OAuth JSON once.',
            ),
            const SizedBox(height: 14),
            if (hasOAuth)
              NocturneButton(
                label: 'Sign in with Google',
                icon: Icons.login_rounded,
                loading: ctrl.isSigningIn,
                onPressed: ctrl.isSigningIn ? null : ctrl.signInWithGoogle,
              )
            else
              NocturneButton.glass(
                label: 'Load OAuth config JSON',
                icon: Icons.file_upload_outlined,
                onPressed: () => _showDeveloperOAuthImportDialog(ctrl),
              ),
          ],
        ),
      );
    }

    final parts = user.name.trim().split(RegExp(r'\s+'));
    final initials = parts
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();

    return NocturneTile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: TracklyColors.surface2,
                  shape: BoxShape.circle,
                  border: Border.all(color: TracklyColors.line2),
                ),
                child: Text(
                  initials.isEmpty ? '?' : initials,
                  style: const TextStyle(
                    fontFamily: TracklyTheme.fontDisplay,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: TracklyColors.text,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: TracklyColors.text,
                      ),
                    ),
                    Text(
                      user.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 13, color: TracklyColors.text2),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  color: TracklyColors.success,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'Gmail read-only · Drive file only',
                style: TextStyle(fontSize: 12.5, color: TracklyColors.success),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              NocturneButton.glass(
                label: 'Sign out',
                icon: Icons.logout_rounded,
                height: 42,
                onPressed: ctrl.signOut,
              ),
              NocturneButton.danger(
                label: 'Drive data',
                icon: Icons.cloud_off_outlined,
                height: 42,
                onPressed:
                    ctrl.isSyncing ? null : () => _confirmRemoveDriveData(ctrl),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------- AI

  Widget _aiTile(TracklyController ctrl) {
    final p = ctrl.selectedProvider;
    final hasSavedKey = ctrl.activeApiKey.trim().isNotEmpty;
    return NocturneTile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: TracklyColors.surface2,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: TracklyColors.line2),
                ),
                child: const Icon(Icons.auto_awesome_rounded,
                    color: Colors.white, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('AI email reader',
                        style: TextStyle(
                            fontSize: 12, color: TracklyColors.text3)),
                    Text(
                      p.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: TracklyColors.text,
                      ),
                    ),
                    Text(
                      providerModelLine(p),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, color: TracklyColors.text2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              NocturneButton.glass(
                label: 'Change',
                height: 40,
                onPressed: () async {
                  final chosen = await showProviderSheet(context, p);
                  await _onProviderChanged(chosen);
                },
              ),
            ],
          ),
          if (p == AiProviderType.copilot) ...[
            const SizedBox(height: 14),
            Builder(
              builder: (_) {
                if (_copilotEndpointController.text.trim().isEmpty &&
                    ctrl.copilotEndpoint.isNotEmpty) {
                  _copilotEndpointController.text = ctrl.copilotEndpoint;
                }
                return TextField(
                  controller: _copilotEndpointController,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    labelText: 'Copilot / GitHub Models endpoint',
                    hintText:
                        'https://models.github.ai/inference/chat/completions',
                  ),
                );
              },
            ),
            if (hasSavedKey && !_isReplacingApiKey) ...[
              const SizedBox(height: 10),
              NocturneButton.glass(
                label: 'Save endpoint',
                icon: Icons.link_rounded,
                height: 42,
                onPressed: () async {
                  await ctrl.saveCopilotEndpoint(
                      _copilotEndpointController.text);
                  _toast('Copilot endpoint updated.');
                },
              ),
            ],
          ],
          if (p.requiresApiKey) ...[
            const SizedBox(height: 14),
            if (hasSavedKey && !_isReplacingApiKey)
              Container(
                padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                decoration: BoxDecoration(
                  color: TracklyColors.surface2,
                  borderRadius: BorderRadius.circular(TracklyTheme.inputRadius),
                  border: Border.all(color: TracklyColors.line),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.key_rounded,
                        color: TracklyColors.success, size: 18),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'API key saved on this device',
                        style: TextStyle(
                          fontWeight: FontWeight.w500,
                          color: TracklyColors.text,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _apiKeyController.clear();
                        _obscureApiKey = true;
                        _isReplacingApiKey = true;
                      }),
                      child: const Text('Replace'),
                    ),
                    TextButton(
                      onPressed: () async {
                        await ctrl.clearApiKey(p);
                        _toast('${p.displayName} API key removed.');
                      },
                      child: const Text('Remove',
                          style: TextStyle(color: TracklyColors.rejected)),
                    ),
                  ],
                ),
              )
            else
              _apiKeyEditor(ctrl, p, showCancel: hasSavedKey),
          ],
        ],
      ),
    );
  }

  Widget _apiKeyEditor(
    TracklyController ctrl,
    AiProviderType p, {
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
            labelText: '${p.displayName} API key',
            hintText: p.apiKeyHint,
            suffixIcon: IconButton(
              tooltip: _obscureApiKey ? 'Show key' : 'Hide key',
              icon: Icon(_obscureApiKey
                  ? Icons.visibility_rounded
                  : Icons.visibility_off_rounded),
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
            NocturneButton(
              label: 'Save API key',
              icon: Icons.key_rounded,
              height: 44,
              onPressed: () async {
                final keyText = _apiKeyController.text.trim();
                if (keyText.isEmpty) return;
                await ctrl.saveApiKey(p, keyText);
                if (p == AiProviderType.copilot) {
                  await ctrl.saveCopilotEndpoint(
                      _copilotEndpointController.text);
                }
                if (!mounted) return;
                setState(() {
                  _apiKeyController.clear();
                  _isReplacingApiKey = false;
                });
                _toast('${p.displayName} key saved on this device.');
              },
            ),
            if (showCancel)
              NocturneButton(
                kind: NocturneButtonKind.ghost,
                label: 'Cancel',
                height: 44,
                onPressed: () => setState(() {
                  _apiKeyController.clear();
                  _isReplacingApiKey = false;
                }),
              ),
          ],
        ),
      ],
    );
  }

  // ----------------------------------------------------------- auto-scan

  String _everyLabel(int mins) =>
      mins % 60 == 0 ? 'every ${mins ~/ 60} h' : 'every $mins min';

  Future<void> _setCustomInterval(TracklyController ctrl) async {
    final n = int.tryParse(_customController.text.trim());
    if (n == null) {
      setState(() => _customError = 'Enter a number.');
      return;
    }
    final mins = _customHours ? n * 60 : n;
    if (mins < 5) {
      setState(() => _customError = 'Minimum is 5 minutes.');
      return;
    }
    if (mins > 1440) {
      setState(() => _customError = 'Maximum is 24 hours.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await ctrl.setAutoScan(intervalMinutes: mins);
    if (!mounted) return;
    setState(() {
      _customOpen = false;
      _customError = null;
    });
  }

  Widget _autoScanTile(TracklyController ctrl) {
    final current = ctrl.autoScanIntervalMinutes;
    final presetIndex = _presets.indexOf(current);
    final isCustom = presetIndex < 0;

    return NocturneTile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _tileTitle(
                  'Auto-scan',
                  subtitle: ctrl.autoScanEnabled
                      ? 'Scans your inbox and syncs Drive ${_everyLabel(current)}.'
                      : 'Off. Runs only when you tap Scan.',
                ),
              ),
              const SizedBox(width: 12),
              NocturneToggle(
                value: ctrl.autoScanEnabled,
                semanticLabel: 'Auto-scan',
                onChanged: (enabled) => ctrl.setAutoScan(enabled: enabled),
              ),
            ],
          ),
          AnimatedSize(
            duration: TracklyMotion.d(context, TracklyTheme.standardDuration),
            curve: TracklyTheme.smoothCurve,
            child: !ctrl.autoScanEnabled
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 16),
                      NocturneSegmented(
                        labels: _presetLabels,
                        selected: presetIndex,
                        onSelect: (i) =>
                            ctrl.setAutoScan(intervalMinutes: _presets[i]),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'On Android, background checks also run at least every 15 min.',
                        style: TextStyle(
                            fontSize: 12, color: TracklyColors.text3),
                      ),
                      const SizedBox(height: 12),
                      if (!_customOpen)
                        SizedBox(
                          width: double.infinity,
                          child: NocturnePill(
                            label: isCustom
                                ? 'Custom · ${_everyLabel(current)}'
                                : 'Custom interval',
                            icon: Icons.edit_outlined,
                            selected: isCustom,
                            dashed: !isCustom,
                            onTap: () => setState(() {
                              _customOpen = true;
                              _customError = null;
                              _customHours =
                                  isCustom && current % 60 == 0;
                              _customController.text = isCustom
                                  ? '${_customHours ? current ~/ 60 : current}'
                                  : '';
                            }),
                          ),
                        )
                      else
                        _customEditor(ctrl),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _customEditor(TracklyController ctrl) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: 110,
              child: TextField(
                controller: _customController,
                autofocus: true,
                keyboardType: TextInputType.number,
                maxLength: 4,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: kMono.copyWith(fontSize: 16, color: TracklyColors.text),
                decoration: const InputDecoration(
                  counterText: '',
                  hintText: '45',
                ),
                onSubmitted: (_) => _setCustomInterval(ctrl),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: NocturneSegmented(
                labels: const ['Minutes', 'Hours'],
                selected: _customHours ? 1 : 0,
                onSelect: (i) => setState(() => _customHours = i == 1),
              ),
            ),
          ],
        ),
        if (_customError != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _customError!,
                style:
                    const TextStyle(fontSize: 12, color: TracklyColors.danger),
              ),
            ),
          ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            NocturneButton(
              kind: NocturneButtonKind.ghost,
              label: 'Cancel',
              height: 42,
              onPressed: () => setState(() {
                _customOpen = false;
                _customError = null;
              }),
            ),
            const SizedBox(width: 8),
            NocturneButton(
              label: 'Set interval',
              height: 42,
              onPressed: () => _setCustomInterval(ctrl),
            ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------- scan memory (halves)

  Widget _searchStartTile(TracklyController ctrl, DateFormat dateFmt) {
    final start = ctrl.data.scanStartDate;
    final last = ctrl.data.lastScanDate;
    return NocturneTile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const NocturneOverline('Search start'),
          const SizedBox(height: 8),
          Text(
            start == null ? 'Not set' : dateFmt.format(start),
            style: const TextStyle(
              fontFamily: TracklyTheme.fontDisplay,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: TracklyColors.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            last == null ? 'Never scanned' : 'Last scan ${dateFmt.format(last)}',
            style: const TextStyle(fontSize: 12, color: TracklyColors.text3),
          ),
          const Spacer(),
          const SizedBox(height: 12),
          NocturneButton.glass(
            label: 'Change date',
            height: 40,
            expand: true,
            onPressed: _pickStartDate,
          ),
        ],
      ),
    );
  }

  Widget _fingerprintTile(TracklyController ctrl) {
    final count = ctrl.data.fingerprints.length;
    return NocturneTile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const NocturneOverline('Fingerprinted'),
          const SizedBox(height: 6),
          CountUpText(
            count,
            style: const TextStyle(
              fontFamily: TracklyTheme.fontDisplay,
              fontSize: 28,
              fontWeight: FontWeight.w700,
              color: TracklyColors.text,
            ),
          ),
          const Text('emails remembered',
              style: TextStyle(fontSize: 12, color: TracklyColors.text3)),
          const Spacer(),
          const SizedBox(height: 12),
          NocturneButton.glass(
            label: 'Reset',
            height: 40,
            expand: true,
            onPressed: count == 0
                ? null
                : () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Reset scan memory?'),
                        content: const Text(
                          'This keeps your job list, but clears remembered email fingerprints '
                          'so the next scan re-checks from your Start Date.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            child: const Text('Cancel'),
                          ),
                          NocturneButton(
                            label: 'Reset',
                            height: 44,
                            onPressed: () => Navigator.of(ctx).pop(true),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) await ctrl.resetScanMemory();
                  },
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------- logging / calm

  Widget _loggingTile(TracklyController ctrl) {
    return AnimatedBuilder(
      animation: AppLogger.instance,
      builder: (context, _) {
        final on = AppLogger.instance.deepLoggingEnabled;
        final count = AppLogger.instance.entries.length;
        return NocturneTile(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _tileTitle(
                      'Diagnostic logging',
                      subtitle:
                          'Masked in-app logs for OAuth, Drive, Gmail and AI.',
                    ),
                  ),
                  const SizedBox(width: 12),
                  NocturneToggle(
                    value: on,
                    semanticLabel: 'Diagnostic logging',
                    onChanged: ctrl.setDeepLoggingEnabled,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              NocturneButton.glass(
                label: on
                    ? 'View / copy logs ($count)'
                    : 'Turn logging on to view logs',
                icon: Icons.receipt_long_rounded,
                expand: true,
                height: 44,
                onPressed: on
                    ? () => Navigator.of(context).push(
                          TracklyPageRoute(builder: (_) => const LogsScreen()),
                        )
                    : null,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _calmTile() {
    return ValueListenableBuilder<bool>(
      valueListenable: TracklyMotion.calm,
      builder: (context, calm, _) => NocturneTile(
        child: Row(
          children: [
            Expanded(
              child: _tileTitle(
                'Calm mode',
                subtitle: 'Turns off all animation and motion.',
              ),
            ),
            const SizedBox(width: 12),
            NocturneToggle(
              value: calm,
              semanticLabel: 'Calm mode',
              onChanged: (v) => TracklyMotion.calm.value = v,
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------- bin & legal

  Widget _binTile(TracklyController ctrl) {
    final count = ctrl.data.trashedJobs.length;
    return NocturneTile(
      onTap: () => Navigator.of(context).push(
        TracklyPageRoute(builder: (_) => TrashBinScreen(controller: ctrl)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.delete_outline_rounded,
              size: 22, color: TracklyColors.text2),
          const SizedBox(height: 10),
          const Text('Delete bin',
              style: TextStyle(
                  fontWeight: FontWeight.w600, color: TracklyColors.text)),
          const SizedBox(height: 2),
          Text(
            '$count · 30-day recovery',
            style: kMono.copyWith(color: TracklyColors.text3),
          ),
        ],
      ),
    );
  }

  Widget _privacyTile() {
    return NocturneTile(
      onTap: () => _showPolicySheet(0),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.privacy_tip_outlined, size: 22, color: TracklyColors.text2),
          SizedBox(height: 10),
          Text('Privacy policy',
              style: TextStyle(
                  fontWeight: FontWeight.w600, color: TracklyColors.text)),
          SizedBox(height: 2),
          Text('Read-only Gmail',
              style: TextStyle(fontSize: 12, color: TracklyColors.text3)),
        ],
      ),
    );
  }

  Widget _termsTile() {
    return NocturneTile(
      onTap: () => _showPolicySheet(1),
      child: const Row(
        children: [
          Icon(Icons.description_outlined, size: 22, color: TracklyColors.text2),
          SizedBox(width: 12),
          Expanded(
            child: Text('Terms of service',
                style: TextStyle(
                    fontWeight: FontWeight.w600, color: TracklyColors.text)),
          ),
          Icon(Icons.chevron_right_rounded, color: TracklyColors.text3),
        ],
      ),
    );
  }

  Future<void> _openUrl(String url) async {
    final parsed = Uri.tryParse(url.trim());
    if (parsed != null && parsed.scheme == 'https') {
      await launchUrl(parsed, mode: LaunchMode.externalApplication);
    }
  }

  void _showPolicySheet(int initialTab) {
    final privacyUrl = AppOAuthConfig.privacyPolicyUrl.trim();
    final termsUrl = AppOAuthConfig.termsOfServiceUrl.trim();
    var tab = initialTab;
    showFrostedModalSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 18),
                    decoration: BoxDecoration(
                      color: TracklyColors.line2,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                NocturneSegmented(
                  labels: const ['Privacy', 'Terms'],
                  selected: tab,
                  onSelect: (i) => setSheet(() => tab = i),
                ),
                const SizedBox(height: 18),
                if (tab == 0) ...[
                  const NocturneHeading('Privacy policy'),
                  const SizedBox(height: 10),
                  const Text(
                    'Trackly requests read-only Gmail access (gmail.readonly) strictly to '
                    'detect job application updates and drive.file strictly to sync your own '
                    'trackly_data.json tracker file.\n\n'
                    'Your emails and job history are stored only on your device and in your '
                    'personal Google Drive—never sold or used for ads or model training, in '
                    'compliance with the Google API Services User Data Policy (Limited Use).\n\n'
                    'You can Sign Out in Settings or revoke access anytime at '
                    'myaccount.google.com/permissions.',
                    style: TextStyle(height: 1.5, color: TracklyColors.text2),
                  ),
                  if (privacyUrl.startsWith('https')) ...[
                    const SizedBox(height: 16),
                    NocturneButton.glass(
                      label: 'Open full privacy policy',
                      icon: Icons.open_in_new_rounded,
                      onPressed: () => _openUrl(privacyUrl),
                    ),
                  ],
                ] else ...[
                  const NocturneHeading('Terms of service'),
                  const SizedBox(height: 10),
                  Text(
                    termsUrl.startsWith('https')
                        ? 'The full Terms of Service are published online.'
                        : 'The Terms of Service link is not configured in this build.',
                    style: const TextStyle(
                        height: 1.5, color: TracklyColors.text2),
                  ),
                  if (termsUrl.startsWith('https')) ...[
                    const SizedBox(height: 16),
                    NocturneButton.glass(
                      label: 'Open terms of service',
                      icon: Icons.open_in_new_rounded,
                      onPressed: () => _openUrl(termsUrl),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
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
        NocturneButton(
          label: 'Import & hide',
          height: 44,
          onPressed: _submit,
        ),
      ],
    );
  }
}
