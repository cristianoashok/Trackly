/// AI API providers supported in Trackly's Settings.
/// Gemini is wired and active first for free-tier testing; ChatGPT, Claude,
/// and Copilot are listed with API key persistence ready for future activation.
enum AiProviderType {
  gemini,
  chatgpt,
  claude,
  copilot,
  rulesOnly;

  String get displayName {
    switch (this) {
      case AiProviderType.gemini:
        return 'Google Gemini';
      case AiProviderType.chatgpt:
        return 'ChatGPT (OpenAI)';
      case AiProviderType.claude:
        return 'Claude (Anthropic)';
      case AiProviderType.copilot:
        return 'Copilot (GitHub / Azure)';
      case AiProviderType.rulesOnly:
        return 'Basic Mode (No AI)';
    }
  }

  String get badgeLabel {
    switch (this) {
      case AiProviderType.gemini:
        return 'Active • Free Tier';
      case AiProviderType.chatgpt:
        return 'Listed • Coming Next';
      case AiProviderType.claude:
        return 'Listed • Coming Next';
      case AiProviderType.copilot:
        return 'Listed • Coming Next';
      case AiProviderType.rulesOnly:
        return 'Offline Keywords';
    }
  }

  String get helperDescription {
    switch (this) {
      case AiProviderType.gemini:
        return 'Uses Gemini 3.5 Flash-Lite via Google AI Studio (free tier available).';
      case AiProviderType.chatgpt:
        return 'Save your OpenAI API key now; connector ready for activation.';
      case AiProviderType.claude:
        return 'Save your Anthropic API key now; connector ready for activation.';
      case AiProviderType.copilot:
        return 'Uses GitHub Models or Azure OpenAI key (consumer Copilot has no standalone key).';
      case AiProviderType.rulesOnly:
        return 'Keyword matching only — no API key required.';
    }
  }

  bool get requiresApiKey => this != AiProviderType.rulesOnly;

  bool get isActiveForScanning =>
      this == AiProviderType.gemini || this == AiProviderType.rulesOnly;

  static AiProviderType fromString(String? raw) {
    for (final value in AiProviderType.values) {
      if (value.name == raw) return value;
    }
    return AiProviderType.gemini;
  }
}
