/// AI API providers supported in Trackly's Settings.
/// Gemini, ChatGPT (OpenAI), Claude (Anthropic), Copilot (GitHub Models / Azure),
/// and offline Rules-only mode are all active for scanning.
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
        return 'Active • OpenAI';
      case AiProviderType.claude:
        return 'Active • Anthropic';
      case AiProviderType.copilot:
        return 'Active • GitHub / Azure';
      case AiProviderType.rulesOnly:
        return 'Offline Keywords';
    }
  }

  String get helperDescription {
    switch (this) {
      case AiProviderType.gemini:
        return 'Uses Gemini 3.5 Flash-Lite via Google AI Studio (free tier available).';
      case AiProviderType.chatgpt:
        return 'Uses GPT-4.1 mini via OpenAI API (falls back to GPT-4o mini if needed).';
      case AiProviderType.claude:
        return 'Uses Claude Haiku 4.5 via Anthropic Messages API.';
      case AiProviderType.copilot:
        return 'Uses GPT-4.1 mini via GitHub Models (PAT with models:read) or your Azure OpenAI endpoint.';
      case AiProviderType.rulesOnly:
        return 'Keyword matching only — no API key required.';
    }
  }

  String get apiKeyHint {
    switch (this) {
      case AiProviderType.gemini:
        return 'Paste your personal Google AI Studio key (AIza...)';
      case AiProviderType.chatgpt:
        return 'Paste your OpenAI API key (sk-...)';
      case AiProviderType.claude:
        return 'Paste your Anthropic API key (sk-ant-...)';
      case AiProviderType.copilot:
        return 'Paste your GitHub PAT (github_pat_...) or Azure OpenAI key';
      case AiProviderType.rulesOnly:
        return '';
    }
  }

  bool get requiresApiKey => this != AiProviderType.rulesOnly;

  bool get isActiveForScanning => true;

  static AiProviderType fromString(String? raw) {
    for (final value in AiProviderType.values) {
      if (value.name == raw) return value;
    }
    return AiProviderType.gemini;
  }
}
