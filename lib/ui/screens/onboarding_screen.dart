import 'package:material_ui/material_ui.dart';

import '../../state/trackly_controller.dart';
import '../theme/trackly_theme.dart';
import '../widgets/ai_data_notice.dart';
import '../widgets/first_scan_dialog.dart';
import '../widgets/nocturne_widgets.dart';
import '../widgets/provider_cards.dart';

/// Three-step first-run flow: Google sign-in, AI reader, scan start date.
/// Uses the same controller calls as Settings and the first-scan dialog.
class OnboardingScreen extends StatefulWidget {
  final TracklyController controller;
  final ValueChanged<DateTime> onStartScan;
  final VoidCallback onSkip;
  final VoidCallback onOpenSettings;

  const OnboardingScreen({
    super.key,
    required this.controller,
    required this.onStartScan,
    required this.onSkip,
    required this.onOpenSettings,
  });

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  int _step = 0;
  DateTime _date = StartDateCards.daysAgo(30);
  final _keyController = TextEditingController();
  bool _obscure = true;
  bool _changeDate = false;
  late final AnimationController _words = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TracklyMotion.off(context)) {
      _words.value = 1;
    } else if (_words.value == 0) {
      _words.forward();
    }
  }

  @override
  void dispose() {
    _keyController.dispose();
    _words.dispose();
    super.dispose();
  }

  Future<void> _continueFromAi() async {
    final ctrl = widget.controller;
    final key = _keyController.text.trim();
    if (key.isNotEmpty) {
      if (!await ensureAiDataNotice(context, ctrl, ctrl.selectedProvider)) {
        return;
      }
      await ctrl.saveApiKey(ctrl.selectedProvider, key);
      _keyController.clear();
    }
    if (mounted) setState(() => _step = 2);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      for (var i = 0; i < 3; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: TweenAnimationBuilder<double>(
                              tween: Tween<double>(end: i <= _step ? 1.0 : 0.0),
                              duration: TracklyMotion.d(context,
                                  const Duration(milliseconds: 700)),
                              curve: TracklyTheme.smoothCurve,
                              builder: (_, v, _) => LinearProgressIndicator(
                                value: v,
                                minHeight: 4,
                                color: Colors.white,
                                backgroundColor: TracklyColors.surface3,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: widget.onSkip,
                      child: const Text('Set up later'),
                    ),
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: TracklyMotion.d(
                          context, TracklyTheme.smoothDuration),
                      child: KeyedSubtree(
                        key: ValueKey(_step),
                        child: _step == 0
                            ? _stepGoogle()
                            : _step == 1
                                ? _stepAi()
                                : _stepDate(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _headline() {
    const words = ['Your', 'job', 'hunt,', 'on', 'autopilot.'];
    return AnimatedBuilder(
      animation: _words,
      builder: (_, _) => Wrap(
        alignment: WrapAlignment.center,
        spacing: 10,
        children: [
          for (var i = 0; i < words.length; i++)
            Opacity(
              opacity: ((_words.value * (words.length + 1)) - i)
                  .clamp(0.0, 1.0),
              child: Text(
                words[i],
                style: TextStyle(
                  fontFamily: TracklyTheme.fontDisplay,
                  fontSize: 44,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                  letterSpacing: -1.2,
                  color: i >= 3 ? TracklyColors.text2 : TracklyColors.text,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _stepGoogle() {
    final ctrl = widget.controller;
    final signedIn = ctrl.user != null;
    return Column(
      children: [
        const Spacer(),
        const OrbitingLogo(size: 88),
        const SizedBox(height: 26),
        _headline(),
        const SizedBox(height: 14),
        const Text(
          'Trackly reads job emails, finds every application and keeps the status up to date.',
          textAlign: TextAlign.center,
          style: TextStyle(height: 1.45, color: TracklyColors.text2),
        ),
        const Spacer(),
        if (signedIn) ...[
          Text(
            'Signed in as ${ctrl.user!.email}',
            style: const TextStyle(color: TracklyColors.text2),
          ),
          const SizedBox(height: 12),
          NocturneButton(
            label: 'Continue',
            icon: Icons.arrow_forward_rounded,
            expand: true,
            onPressed: () => setState(() => _step = 1),
          ),
        ] else
          NocturneButton(
            label: ctrl.hasAppOAuthConfigured
                ? 'Continue with Google'
                : 'Connect Google in Settings',
            icon: Icons.login_rounded,
            expand: true,
            loading: ctrl.isSigningIn,
            onPressed: ctrl.isSigningIn
                ? null
                : (ctrl.hasAppOAuthConfigured
                    ? ctrl.signInWithGoogle
                    : widget.onOpenSettings),
          ),
      ],
    );
  }

  Widget _stepAi() {
    final ctrl = widget.controller;
    final p = ctrl.selectedProvider;
    final needsKey = p.requiresApiKey && ctrl.activeApiKey.trim().isEmpty;
    return ListView(
      children: [
        const SizedBox(height: 8),
        const NocturneHeading('Pick your AI email reader'),
        const SizedBox(height: 6),
        const Text(
          'You can change this any time in Settings.',
          style: TextStyle(color: TracklyColors.text2),
        ),
        const SizedBox(height: 18),
        ProviderRadioCards(
          selected: p,
          onSelect: (np) async {
            await ctrl.setAiProvider(np);
            _keyController.clear();
          },
        ),
        if (needsKey) ...[
          const SizedBox(height: 6),
          TextField(
            controller: _keyController,
            autocorrect: false,
            enableSuggestions: false,
            obscureText: _obscure,
            decoration: InputDecoration(
              labelText: '${p.displayName} API key',
              hintText: p.apiKeyHint,
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Show key' : 'Hide key',
                icon: Icon(_obscure
                    ? Icons.visibility_rounded
                    : Icons.visibility_off_rounded),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        NocturneButton(
          label: 'Continue',
          icon: Icons.arrow_forward_rounded,
          expand: true,
          onPressed: _continueFromAi,
        ),
      ],
    );
  }

  Widget _stepDate() {
    final ctrl = widget.controller;
    // Returning user: Drive sync already restored their tracker, so there is
    // no start date to pick. Show what came back and go straight in.
    if (ctrl.data.scanStartDate != null && !_changeDate) {
      final n = ctrl.data.jobs.length;
      return Column(
        children: [
          const Spacer(),
          const TracklyLogoMark(size: 72),
          const SizedBox(height: 24),
          const NocturneHeading('Welcome back'),
          const SizedBox(height: 8),
          Text(
            n == 0
                ? 'Your tracker was restored from Google Drive.'
                : 'We restored $n ${n == 1 ? 'application' : 'applications'} from your Google Drive.',
            textAlign: TextAlign.center,
            style: const TextStyle(height: 1.45, color: TracklyColors.text2),
          ),
          const Spacer(),
          NocturneButton(
            label: 'Go to my jobs',
            icon: Icons.arrow_forward_rounded,
            expand: true,
            onPressed: widget.onSkip,
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => setState(() {
              _date = ctrl.data.scanStartDate!;
              _changeDate = true;
            }),
            child: const Text('Use a different start date'),
          ),
        ],
      );
    }
    if (ctrl.data.scanStartDate != null && _changeDate) {
      return ListView(
        children: [
          const SizedBox(height: 8),
          const NocturneHeading('When did you start applying?'),
          const SizedBox(height: 6),
          const Text(
            'Your saved jobs stay. Trackly will use this date for future scans.',
            style: TextStyle(height: 1.45, color: TracklyColors.text2),
          ),
          const SizedBox(height: 20),
          StartDateCards(
            selected: _date,
            onChanged: (d) => setState(() => _date = d),
          ),
          const SizedBox(height: 24),
          NocturneButton(
            label: 'Save and go to my jobs',
            icon: Icons.check_rounded,
            expand: true,
            onPressed: () async {
              await ctrl.setScanStartDate(_date);
              widget.onSkip();
            },
          ),
        ],
      );
    }
    return ListView(
      children: [
        const SizedBox(height: 8),
        const NocturneHeading('When did you start applying?'),
        const SizedBox(height: 6),
        const Text(
          'Trackly scans from this date to today once, then only checks new mail.',
          style: TextStyle(height: 1.45, color: TracklyColors.text2),
        ),
        const SizedBox(height: 20),
        StartDateCards(
          selected: _date,
          onChanged: (d) => setState(() => _date = d),
        ),
        const SizedBox(height: 24),
        NocturneButton(
          label: 'Start scanning',
          icon: Icons.radar_rounded,
          expand: true,
          onPressed: () => widget.onStartScan(_date),
        ),
      ],
    );
  }
}
