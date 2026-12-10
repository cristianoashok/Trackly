import 'package:material_ui/material_ui.dart';

import '../../models/ai_provider.dart';
import '../theme/trackly_theme.dart';
import 'glass_surface.dart';
import 'nocturne_widgets.dart';

/// Short "model · note" line for each provider (taken from its description).
String providerModelLine(AiProviderType p) {
  switch (p) {
    case AiProviderType.gemini:
      return 'Gemini 3.5 Flash-Lite · free tier available';
    case AiProviderType.chatgpt:
      return 'GPT-4.1 mini · OpenAI key';
    case AiProviderType.claude:
      return 'Claude Haiku 4.5 · Anthropic key';
    case AiProviderType.copilot:
      return 'GPT-4.1 mini · GitHub or Azure';
    case AiProviderType.rulesOnly:
      return 'Keyword matching · no key needed';
  }
}

/// Radio cards for choosing the AI email reader. No badges.
class ProviderRadioCards extends StatelessWidget {
  final AiProviderType selected;
  final ValueChanged<AiProviderType> onSelect;

  const ProviderRadioCards({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final p in AiProviderType.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: NocturneTappable(
              onTap: () => onSelect(p),
              selected: p == selected,
              semanticLabel: p.displayName,
              pressedScale: 0.98,
              borderRadius: BorderRadius.circular(TracklyTheme.cardRadius),
              child: AnimatedContainer(
                duration: TracklyTheme.standardDuration,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: TracklyColors.surface1,
                  borderRadius:
                      BorderRadius.circular(TracklyTheme.cardRadius),
                  border: Border.all(
                    color: p == selected
                        ? const Color(0x99FFFFFF)
                        : TracklyColors.line,
                  ),
                ),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: TracklyTheme.standardDuration,
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: p == selected ? Colors.white : Colors.transparent,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: p == selected
                              ? Colors.white
                              : TracklyColors.line2,
                          width: 1.5,
                        ),
                      ),
                      child: p == selected
                          ? const Icon(Icons.check_rounded,
                              size: 16, color: Colors.black)
                          : null,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.displayName,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: TracklyColors.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            providerModelLine(p),
                            style: const TextStyle(
                              fontSize: 12,
                              color: TracklyColors.text2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Bottom sheet with the provider radio cards. Pops with the choice.
Future<AiProviderType?> showProviderSheet(
  BuildContext context,
  AiProviderType current,
) {
  return showFrostedModalSheet<AiProviderType>(
    context: context,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
            const NocturneHeading('AI email reader'),
            const SizedBox(height: 6),
            const Text(
              'Choose which model reads your job emails.',
              style: TextStyle(color: TracklyColors.text2),
            ),
            const SizedBox(height: 16),
            ProviderRadioCards(
              selected: current,
              onSelect: (p) => Navigator.of(ctx).pop(p),
            ),
          ],
        ),
      ),
    ),
  );
}
