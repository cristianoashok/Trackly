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

  static AiProviderType fromString(String? raw) {
    for (final value in AiProviderType.values) {
      if (value.name == raw) return value;
    }
    return AiProviderType.gemini;
  }
}
