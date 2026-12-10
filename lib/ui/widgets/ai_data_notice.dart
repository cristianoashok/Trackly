import 'package:material_ui/material_ui.dart';

import '../../models/ai_provider.dart';
import '../../state/trackly_controller.dart';
import '../theme/trackly_theme.dart';
import 'nocturne_widgets.dart';

/// Makes sure the user has agreed to send candidate job emails to [provider]
/// before Trackly does so. Returns true when it is OK to go ahead: the
/// provider needs no key (Basic Mode), the user already agreed, or they agree
/// now. Returns false if they decline.
Future<bool> ensureAiDataNotice(
  BuildContext context,
  TracklyController ctrl,
  AiProviderType provider,
) async {
  if (!ctrl.needsAiNoticeFor(provider)) return true;
  final agreed = await showAiDataNotice(context, provider);
  if (agreed) await ctrl.acceptAiNotice(provider);
  return agreed;
}

/// Shows what Trackly sends to an AI provider. With [readOnly] it is just an
/// explanation with a Close button (used from Settings).
Future<bool> showAiDataNotice(
  BuildContext context,
  AiProviderType provider, {
  bool readOnly = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: readOnly,
    builder: (ctx) => AlertDialog(
      title: const Text('What Trackly sends to AI'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'When you scan with ${provider.displayName}, Trackly sends some of '
                'your emails straight from this device to ${provider.displayName}, '
                'using your own API key.',
                style: const TextStyle(color: TracklyColors.text, height: 1.45),
              ),
              const SizedBox(height: 14),
              const _Point(
                'What is sent',
                'Only emails that look job-related: the sender, the subject and '
                'the email text (long emails are shortened).',
              ),
              const _Point(
                'Why',
                'To find the company, role, status and any deadlines or links, '
                'so your job list fills itself in.',
              ),
              _Point(
                'Who sees it',
                'Only ${provider.displayName}. Trackly has no server of its own, '
                'so nothing passes through us. ${provider.displayName} handles '
                'the text under its own privacy terms for your API key.',
              ),
              const _Point(
                'Prefer not to?',
                'Choose Basic Mode (No AI) in Settings and Trackly matches '
                'emails on this device only.',
              ),
            ],
          ),
        ),
      ),
      actions: readOnly
          ? [
              NocturneButton(
                label: 'Close',
                height: 44,
                onPressed: () => Navigator.of(ctx).pop(true),
              ),
            ]
          : [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Not now'),
              ),
              NocturneButton(
                label: 'I agree',
                height: 44,
                onPressed: () => Navigator.of(ctx).pop(true),
              ),
            ],
    ),
  );
  return result == true;
}

class _Point extends StatelessWidget {
  final String title;
  final String body;
  const _Point(this.title, this.body);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: TracklyTheme.fontDisplay,
              fontWeight: FontWeight.w600,
              fontSize: 14,
              color: TracklyColors.text,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            body,
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.45,
              color: TracklyColors.text2,
            ),
          ),
        ],
      ),
    );
  }
}
