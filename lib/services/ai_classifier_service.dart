import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:http/http.dart' as http;

import '../models/ai_provider.dart';
import '../models/job_application.dart';
import 'app_logger.dart';
import 'gmail_service.dart';

/// Structured result returned by the email classifier (Gemini AI or Rules fallback).
class AiEmailClassification {
  final bool isJobEmail;
  final String company;
  final String role;
  final JobStatus status;
  final String summary;
  final String evidenceQuote;
  final DateTime? nextDeadline;
  final String? deadlineLabel;
  final String? meetingUrl;
  final String? recruiterName;
  final String? recruiterEmail;
  final String? portalUrl;
  final double confidence;

  const AiEmailClassification({
    required this.isJobEmail,
    required this.company,
    required this.role,
    required this.status,
    required this.summary,
    this.evidenceQuote = '',
    this.nextDeadline,
    this.deadlineLabel,
    this.meetingUrl,
    this.recruiterName,
    this.recruiterEmail,
    this.portalUrl,
    required this.confidence,
  });

  AiEmailClassification copyWith({
    DateTime? nextDeadline,
    String? deadlineLabel,
    String? meetingUrl,
    String? recruiterName,
    String? recruiterEmail,
    String? portalUrl,
  }) {
    return AiEmailClassification(
      isJobEmail: isJobEmail,
      company: company,
      role: role,
      status: status,
      summary: summary,
      evidenceQuote: evidenceQuote,
      nextDeadline: nextDeadline ?? this.nextDeadline,
      deadlineLabel: deadlineLabel ?? this.deadlineLabel,
      meetingUrl: meetingUrl ?? this.meetingUrl,
      recruiterName: recruiterName ?? this.recruiterName,
      recruiterEmail: recruiterEmail ?? this.recruiterEmail,
      portalUrl: portalUrl ?? this.portalUrl,
      confidence: confidence,
    );
  }

  factory AiEmailClassification.fromJson(Map<String, dynamic> json) {
    final deadlineStr = (json['deadlineIso'] as String? ?? '').trim();
    final parsedDeadline =
        deadlineStr.isNotEmpty ? DateTime.tryParse(deadlineStr)?.toLocal() : null;
    String? cleanOpt(String key) {
      final v = (json[key] as String? ?? '').trim();
      if (v.isEmpty) return null;
      final lower = v.toLowerCase();
      if (lower == 'null' || lower == 'none' || lower == 'n/a') return null;
      return v;
    }

    String? cleanUrl(String key) {
      final v = cleanOpt(key);
      if (v == null) return null;
      final lower = v.toLowerCase();
      if (!lower.startsWith('https://') && !lower.startsWith('http://')) {
        return null;
      }
      return v;
    }

    String? cleanEmail(String key) {
      final v = cleanOpt(key);
      if (v == null || !v.contains('@')) return null;
      final lower = v.toLowerCase();
      if (lower.contains('noreply') ||
          lower.contains('no-reply') ||
          lower.contains('donotreply') ||
          lower.contains('do-not-reply')) {
        return null;
      }
      return v;
    }

    final rawCompany = (json['company'] as String? ?? '').trim();
    final cleanCompany = rawCompany.toLowerCase() == 'unknown' ? '' : rawCompany;
    final rawRole = (json['role'] as String? ?? '').trim();
    final cleanRole = rawRole.isEmpty ? '' : JobApplication.sanitizeRole(rawRole);

    return AiEmailClassification(
      isJobEmail: json['isJobEmail'] == true,
      company: cleanCompany,
      role: cleanRole,
      status: JobStatus.fromString(json['status'] as String?),
      summary: (json['summary'] as String? ?? '').trim(),
      evidenceQuote: (json['evidence'] as String? ??
              json['evidenceQuote'] as String? ??
              '')
          .trim(),
      nextDeadline: parsedDeadline,
      deadlineLabel: cleanOpt('deadlineLabel'),
      meetingUrl: cleanUrl('meetingUrl'),
      recruiterName: cleanOpt('recruiterName'),
      recruiterEmail: cleanEmail('recruiterEmail'),
      portalUrl: cleanUrl('portalUrl'),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.8,
    );
  }
}

class AiConfigurationException implements Exception {
  final String message;
  const AiConfigurationException(this.message);

  @override
  String toString() => message;
}

class AiRateLimitException implements Exception {
  final String message;
  const AiRateLimitException(this.message);

  @override
  String toString() => message;
}

/// Classifies candidate job emails using the configured AI provider
/// (Google Gemini, ChatGPT / OpenAI, Claude / Anthropic, Copilot / GitHub Models
/// or Azure OpenAI) or the offline rule-based fallback.
class AiClassifierService {
  static const defaultCopilotEndpoint =
      'https://models.github.ai/inference/chat/completions';

  final http.Client _client;
  final Duration initialRetryDelay;

  AiClassifierService({
    http.Client? client,
    this.initialRetryDelay = const Duration(seconds: 2),
  }) : _client = client ?? http.Client();

  Future<AiEmailClassification> classifyEmail({
    required GmailMessageData email,
    required AiProviderType provider,
    required String apiKey,
    String copilotEndpoint = '',
  }) async {
    final trimmedKey = apiKey.trim();
    if (provider.requiresApiKey && trimmedKey.isEmpty) {
      throw AiConfigurationException(
        '${provider.displayName} API key is missing. Add your key in Settings or switch to Basic Mode (No AI).',
      );
    }

    switch (provider) {
      case AiProviderType.gemini:
        final res = await _classifyWithGemini(email: email, apiKey: trimmedKey);
        return enrichWithEmailDetails(res, email);
      case AiProviderType.chatgpt:
        final res = await _classifySingleOpenAiCompatible(
          email: email,
          provider: provider,
          uri: Uri.https('api.openai.com', '/v1/chat/completions'),
          apiKey: trimmedKey,
          models: const ['gpt-4.1-mini', 'gpt-4o-mini'],
        );
        return enrichWithEmailDetails(res, email);
      case AiProviderType.copilot:
        final target = _resolveCopilotTarget(copilotEndpoint);
        final res = await _classifySingleOpenAiCompatible(
          email: email,
          provider: provider,
          uri: target.uri,
          apiKey: trimmedKey,
          models: target.models,
          useAzureApiKeyHeader: target.isAzureOpenAi,
        );
        return enrichWithEmailDetails(res, email);
      case AiProviderType.claude:
        final res = await _classifyWithClaude(email: email, apiKey: trimmedKey);
        return enrichWithEmailDetails(res, email);
      case AiProviderType.rulesOnly:
        return enrichWithEmailDetails(classifyWithRules(email), email);
    }
  }

  /// Classifies a batch of candidate emails in a single AI API call to keep
  /// latency low and stay well below rate limits.
  Future<Map<String, AiEmailClassification>> classifyEmailBatch({
    required List<GmailMessageData> emails,
    required AiProviderType provider,
    required String apiKey,
    String copilotEndpoint = '',
  }) async {
    if (emails.isEmpty) return {};
    if (emails.length == 1) {
      final single = await classifyEmail(
        email: emails.first,
        provider: provider,
        apiKey: apiKey,
        copilotEndpoint: copilotEndpoint,
      );
      return {emails.first.id: single};
    }

    final trimmedKey = apiKey.trim();
    if (provider.requiresApiKey && trimmedKey.isEmpty) {
      throw AiConfigurationException(
        '${provider.displayName} API key is missing. Add your key in Settings or switch to Basic Mode (No AI).',
      );
    }

    Map<String, AiEmailClassification> rawBatch;
    switch (provider) {
      case AiProviderType.gemini:
        rawBatch = await _classifyBatchWithGemini(
          emails: emails,
          apiKey: trimmedKey,
        );
        break;
      case AiProviderType.chatgpt:
        rawBatch = await _classifyBatchOpenAiCompatible(
          emails: emails,
          provider: provider,
          uri: Uri.https('api.openai.com', '/v1/chat/completions'),
          apiKey: trimmedKey,
          models: const ['gpt-4.1-mini', 'gpt-4o-mini'],
        );
        break;
      case AiProviderType.copilot:
        final target = _resolveCopilotTarget(copilotEndpoint);
        rawBatch = await _classifyBatchOpenAiCompatible(
          emails: emails,
          provider: provider,
          uri: target.uri,
          apiKey: trimmedKey,
          models: target.models,
          useAzureApiKeyHeader: target.isAzureOpenAi,
        );
        break;
      case AiProviderType.claude:
        rawBatch = await _classifyBatchWithClaude(
          emails: emails,
          apiKey: trimmedKey,
        );
        break;
      case AiProviderType.rulesOnly:
        return {
          for (final e in emails)
            e.id: enrichWithEmailDetails(classifyWithRules(e), e),
        };
    }

    return {
      for (final e in emails)
        if (rawBatch[e.id] != null)
          e.id: enrichWithEmailDetails(rawBatch[e.id]!, e),
    };
  }

  static ({Uri uri, List<String> models, bool isAzureOpenAi})
      _resolveCopilotTarget(String rawEndpoint) {
    final trimmed = rawEndpoint.trim();
    final effective = trimmed.isEmpty ? defaultCopilotEndpoint : trimmed;
    final parsed = Uri.tryParse(effective);
    if (parsed == null ||
        !parsed.hasScheme ||
        parsed.scheme.toLowerCase() != 'https' ||
        parsed.host.isEmpty) {
      throw const AiConfigurationException(
        'Copilot endpoint must be a valid HTTPS URL (for example https://models.github.ai/inference/chat/completions).',
      );
    }
    final host = parsed.host.toLowerCase();
    final isAzure = host.contains('openai.azure.com') ||
        host.contains('cognitiveservices.azure.com');
    final isGitHubModels = host == 'models.github.ai';
    final models = isGitHubModels
        ? const ['openai/gpt-4.1-mini', 'openai/gpt-4o-mini']
        : const ['gpt-4.1-mini', 'gpt-4o-mini'];
    return (uri: parsed, models: models, isAzureOpenAi: isAzure);
  }

  static String _formatBatchEmails(List<GmailMessageData> emails) {
    final itemsBuffer = StringBuffer();
    for (final email in emails) {
      var snippet = email.bodyText;
      if (snippet.length > 2600) {
        snippet =
            '${snippet.substring(0, 1800)}\n...\n${snippet.substring(snippet.length - 750)}';
      }
      itemsBuffer.writeln('---');
      itemsBuffer.writeln('id: ${email.id}');
      itemsBuffer.writeln('From: ${email.from}');
      itemsBuffer.writeln('Subject: ${email.subject}');
      itemsBuffer.writeln('Date: ${email.receivedAt.toIso8601String()}');
      itemsBuffer.writeln('Body: $snippet');
    }
    return itemsBuffer.toString();
  }

  static const _commonRules = '''
Rules:
- Set "isJobEmail" to true ONLY if the email confirms a job application you submitted OR is an update/reply from a company/recruiter about a job you applied to.
- Set "isJobEmail" to false for job alert digests, newsletters, promotional emails, "join our talent community/network" emails, candidate experience surveys, or recruiter cold outreach for jobs you did not apply to.
- "status" definitions:
  - "applied": confirmation that your application was received/submitted.
  - "test": invitation or link to an online test, coding challenge, assessment, or take-home assignment.
  - "interview": invitation to a recruiter screen, phone call, technical/behavioral interview, or scheduling next steps.
  - "offer": formal or verbal job offer.
  - "rejected": application declined, not selected, "move forward with other candidates", "not moving forward", "unable to advance", "regret to inform", or "position filled".
- IMPORTANT: Many rejection emails start politely with "Thank you for applying" or "Thank you for taking the time to apply". If the email also says "unfortunately", "move forward with other candidates", "not moving forward", "not selected", "unable to advance", "regret to inform", or "decided not to proceed", ALWAYS classify status as "rejected", NEVER "applied".
- "company": clean company name (e.g. "BlackRock", "Stripe", never "Stripe Recruiting Team" or "via Greenhouse").
- "role": specific job title if mentioned, otherwise "General Role" (never output "the position" or "this role").
- "summary": max 12 words describing what happened.
- "evidence": copy one exact short sentence or line from the email proving this status (especially why it was rejected, invited, or offered), or "".
- "deadlineIso": ISO-8601 date/time if an interview time or test deadline is given, else "".
- "deadlineLabel": short label e.g. "Coding test due" or "Recruiter call", else "".
- "meetingUrl": Zoom / Meet / Teams / Calendly / assessment URL if present, else "".
- "recruiterName": human recruiter name if mentioned, else "".
- "recruiterEmail": human recruiter email if not a noreply/automated address, else "".
- "portalUrl": applicant portal link (Workday, Greenhouse, Lever, etc.) if present, else "".
- "confidence": 0.0 to 1.0.''';

  static String _buildBatchPrompt(
    List<GmailMessageData> emails, {
    required bool wrapInItemsObject,
  }) {
    final shape = wrapInItemsObject
        ? '''Return ONLY a valid JSON object with key "items" containing one object per email:
{
  "items": [
    {
      "id": string,
      "isJobEmail": boolean,
      "company": string,
      "role": string,
      "status": "applied" | "test" | "interview" | "offer" | "rejected",
      "summary": string,
      "evidence": string,
      "deadlineIso": string,
      "deadlineLabel": string,
      "meetingUrl": string,
      "recruiterName": string,
      "recruiterEmail": string,
      "portalUrl": string,
      "confidence": number
    }
  ]
}'''
        : '''Return ONLY a valid JSON array with one object per email, using these exact keys:
[
  {
    "id": string,
    "isJobEmail": boolean,
    "company": string,
    "role": string,
    "status": "applied" | "test" | "interview" | "offer" | "rejected",
    "summary": string,
    "evidence": string,
    "deadlineIso": string,
    "deadlineLabel": string,
    "meetingUrl": string,
    "recruiterName": string,
    "recruiterEmail": string,
    "portalUrl": string,
    "confidence": number
  }
]''';

    return '''
You are a precise job-application email parser.
Analyze each email below. $shape

$_commonRules

Emails:
${_formatBatchEmails(emails)}
''';
  }

  static String _buildSinglePrompt(GmailMessageData email) {
    return '''
You are a precise job-application email parser.
Analyze the email below and return ONLY valid JSON with these exact keys:
{
  "isJobEmail": boolean,
  "company": string,
  "role": string,
  "status": "applied" | "test" | "interview" | "offer" | "rejected",
  "summary": string,
  "evidence": string,
  "deadlineIso": string,
  "deadlineLabel": string,
  "meetingUrl": string,
  "recruiterName": string,
  "recruiterEmail": string,
  "portalUrl": string,
  "confidence": number
}

$_commonRules

Email details:
From: ${email.from}
Subject: ${email.subject}
Date: ${email.receivedAt.toIso8601String()}
Body: ${email.bodyText}
''';
  }

  static String _stripJsonFences(String rawText) {
    var cleaned = rawText
        .replaceAll(RegExp(r'^```json\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^```\s*', multiLine: true), '')
        .replaceAll(RegExp(r'```$', multiLine: true), '')
        .trim();
    if (!cleaned.startsWith('{') && !cleaned.startsWith('[')) {
      final firstObj = cleaned.indexOf('{');
      final firstArr = cleaned.indexOf('[');
      int start = -1;
      String endChar = '}';
      if (firstArr >= 0 && (firstObj < 0 || firstArr < firstObj)) {
        start = firstArr;
        endChar = ']';
      } else if (firstObj >= 0) {
        start = firstObj;
        endChar = '}';
      }
      if (start >= 0) {
        final end = cleaned.lastIndexOf(endChar);
        if (end > start) {
          cleaned = cleaned.substring(start, end + 1);
        }
      }
    }
    return cleaned;
  }

  static Map<String, AiEmailClassification> _parseBatchJsonResponse(
    String rawText,
    List<GmailMessageData> emails,
  ) {
    final cleaned = _stripJsonFences(rawText);
    final decoded = jsonDecode(cleaned);
    List<dynamic>? itemsList;
    if (decoded is List) {
      itemsList = decoded;
    } else if (decoded is Map<String, dynamic>) {
      for (final candidateKey in const ['items', 'results', 'emails', 'data']) {
        final val = decoded[candidateKey];
        if (val is List) {
          itemsList = val;
          break;
        }
      }
      itemsList ??= decoded.values.whereType<List<dynamic>>().firstOrNull;
    }
    if (itemsList == null) {
      throw const FormatException('Expected JSON array/items list from batch AI response.');
    }

    final results = <String, AiEmailClassification>{};
    for (final item in itemsList) {
      if (item is Map<String, dynamic>) {
        final id = (item['id'] as String? ?? '').trim();
        if (id.isNotEmpty) {
          results[id] = AiEmailClassification.fromJson(item);
        }
      }
    }
    for (final email in emails) {
      results.putIfAbsent(email.id, () => classifyWithRules(email));
    }
    return results;
  }

  static AiEmailClassification _parseSingleJsonResponse(String rawText) {
    final cleaned = _stripJsonFences(rawText);
    final decoded = jsonDecode(cleaned);
    if (decoded is List && decoded.isNotEmpty && decoded.first is Map<String, dynamic>) {
      return AiEmailClassification.fromJson(decoded.first as Map<String, dynamic>);
    }
    if (decoded is Map<String, dynamic>) {
      return AiEmailClassification.fromJson(decoded);
    }
    throw const FormatException('Expected JSON object from single AI response.');
  }

  Future<http.Response> _postJsonWithRetry({
    required AiProviderType provider,
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, dynamic> payload,
  }) async {
    final requestBody = jsonEncode(payload);
    late http.Response response;
    const maxAttempts = 6;

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        response = await _client
            .post(uri, headers: headers, body: requestBody)
            .timeout(const Duration(seconds: 30));
      } on SocketException catch (e) {
        if (attempt == maxAttempts) rethrow;
        final wait = initialRetryDelay * attempt;
        AppLogger.instance.warn(
          LogCategory.ai,
          '${provider.displayName} socket error (${e.message}); retrying in ${wait.inSeconds}s...',
        );
        if (wait > Duration.zero) await Future<void>.delayed(wait);
        continue;
      } on http.ClientException catch (e) {
        if (attempt == maxAttempts) rethrow;
        final wait = initialRetryDelay * attempt;
        AppLogger.instance.warn(
          LogCategory.ai,
          '${provider.displayName} connection interrupted (${e.message}); retrying in ${wait.inSeconds}s...',
        );
        if (wait > Duration.zero) await Future<void>.delayed(wait);
        continue;
      } on TimeoutException {
        if (attempt == maxAttempts) rethrow;
        final wait = initialRetryDelay * attempt;
        AppLogger.instance.warn(
          LogCategory.ai,
          '${provider.displayName} request timed out; retrying in ${wait.inSeconds}s...',
        );
        if (wait > Duration.zero) await Future<void>.delayed(wait);
        continue;
      }

      if (response.statusCode == 200) return response;

      if (response.statusCode == 401 || response.statusCode == 403) {
        AppLogger.instance.error(
          LogCategory.ai,
          '${provider.displayName} auth error (${response.statusCode}): ${response.body}',
        );
        throw AiConfigurationException(
          '${provider.displayName} rejected your API key (${response.statusCode}). Please check or replace it in Settings.',
        );
      }

      final status = response.statusCode;
      final lowerBody = response.body.toLowerCase();
      final isRateLimit = status == 429;
      final isBusy = status == 500 || status == 502 || status == 503 || status == 504;

      // Real billing problems only. Gemini's ordinary free-tier "too many
      // requests" (429) message also mentions "plan and billing details", so a
      // 429 is only treated as billing when it says the account has no credit.
      final outOfCredit = status == 402 ||
          lowerBody.contains('insufficient_quota') ||
          lowerBody.contains('credit balance is too low') ||
          (!isRateLimit && !isBusy && lowerBody.contains('billing'));
      if (outOfCredit) {
        AppLogger.instance.error(
          LogCategory.ai,
          '${provider.displayName} billing/quota error ($status): ${response.body}',
        );
        throw AiConfigurationException(
          '${provider.displayName} API credits or quota are exhausted. Check billing or switch AI provider in Settings.',
        );
      }

      if (isRateLimit && _isDailyLimit(lowerBody)) {
        AppLogger.instance.warn(
          LogCategory.ai,
          '${provider.displayName} daily limit reached ($status): ${response.body}',
        );
        throw AiRateLimitException(
          '${provider.displayName} daily free limit reached. Your progress is saved; '
          'tap Scan again tomorrow to finish, or add another AI provider in Settings.',
        );
      }

      if ((isRateLimit || isBusy) && attempt < maxAttempts) {
        final wait = _retryWait(response, attempt);
        AppLogger.instance.warn(
          LogCategory.ai,
          '${provider.displayName} ${isRateLimit ? 'rate-limited' : 'busy'} ($status); '
          'waiting ${wait.inSeconds}s before retry $attempt/${maxAttempts - 1}...',
        );
        if (wait > Duration.zero) await Future<void>.delayed(wait);
        continue;
      }

      break;
    }

    final status = response.statusCode;
    if (status == 429 || status == 500 || status == 502 || status == 503 || status == 504) {
      AppLogger.instance.error(
        LogCategory.ai,
        '${provider.displayName} still unavailable after retries ($status): ${response.body}',
      );
      throw AiRateLimitException(
        status == 429
            ? '${provider.displayName} is limiting requests right now. Your progress is saved; wait a minute and tap Scan again.'
            : '${provider.displayName} is busy right now ($status). Your progress is saved; wait a minute and tap Scan again.',
      );
    }

    return response;
  }

  /// A per-day quota (as opposed to per-minute) will not clear by waiting.
  static bool _isDailyLimit(String lowerBody) =>
      lowerBody.contains('perday') || lowerBody.contains('per day');

  /// How long to wait before retrying: the provider's own hint when it gives
  /// one (Retry-After header or Gemini's "retryDelay": "37s"), otherwise a
  /// growing back-off. Never more than 65 seconds.
  Duration _retryWait(http.Response response, int attempt) {
    Duration? hint;
    final header = response.headers['retry-after'];
    final headerSecs = header == null ? null : int.tryParse(header.trim());
    if (headerSecs != null) hint = Duration(seconds: headerSecs);
    final m = RegExp(r'"retryDelay"\s*:\s*"(\d+(?:\.\d+)?)s"').firstMatch(response.body);
    if (m != null) {
      hint = Duration(milliseconds: (double.parse(m.group(1)!) * 1000).round());
    }
    final fallback = initialRetryDelay * (5 * attempt);
    final wait = hint != null ? hint + const Duration(seconds: 1) : fallback;
    return wait > const Duration(seconds: 65) ? const Duration(seconds: 65) : wait;
  }

  Future<Map<String, AiEmailClassification>> _classifyBatchWithGemini({
    required List<GmailMessageData> emails,
    required String apiKey,
  }) async {
    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/gemini-3.5-flash-lite:generateContent',
    );

    final response = await _postJsonWithRetry(
      provider: AiProviderType.gemini,
      uri: uri,
      headers: {
        'Content-Type': 'application/json',
        'x-goog-api-key': apiKey,
      },
      payload: {
        'contents': [
          {
            'parts': [
              {'text': _buildBatchPrompt(emails, wrapInItemsObject: false)},
            ],
          }
        ],
        'generationConfig': {
          'temperature': 0.1,
          'responseMimeType': 'application/json',
        },
      },
    );

    if (response.statusCode != 200) {
      AppLogger.instance.error(
        LogCategory.ai,
        'Gemini API error (${response.statusCode}): ${response.body}',
      );
      throw Exception(
        'Gemini API error (${response.statusCode}): ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final candidates = decoded['candidates'] as List<dynamic>? ?? const [];
    if (candidates.isEmpty) {
      return {for (final e in emails) e.id: classifyWithRules(e)};
    }

    final content = (candidates.first as Map<String, dynamic>)['content']
        as Map<String, dynamic>?;
    final parts = content?['parts'] as List<dynamic>? ?? const [];
    final rawText = parts.isNotEmpty
        ? ((parts.first as Map<String, dynamic>)['text'] as String? ?? '')
        : '';

    return _parseBatchJsonResponse(rawText, emails);
  }

  Future<AiEmailClassification> _classifyWithGemini({
    required GmailMessageData email,
    required String apiKey,
  }) async {
    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/gemini-3.5-flash-lite:generateContent',
    );

    final response = await _postJsonWithRetry(
      provider: AiProviderType.gemini,
      uri: uri,
      headers: {
        'Content-Type': 'application/json',
        'x-goog-api-key': apiKey,
      },
      payload: {
        'contents': [
          {
            'parts': [
              {'text': _buildSinglePrompt(email)},
            ],
          }
        ],
        'generationConfig': {
          'temperature': 0.1,
          'responseMimeType': 'application/json',
        },
      },
    );

    if (response.statusCode != 200) {
      AppLogger.instance.error(
        LogCategory.ai,
        'Gemini API error (${response.statusCode}): ${response.body}',
      );
      throw Exception(
        'Gemini API error (${response.statusCode}): ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final candidates = decoded['candidates'] as List<dynamic>? ?? const [];
    if (candidates.isEmpty) {
      return classifyWithRules(email);
    }

    final content =
        (candidates.first as Map<String, dynamic>)['content'] as Map<String, dynamic>?;
    final parts = content?['parts'] as List<dynamic>? ?? const [];
    final rawText = parts.isNotEmpty
        ? ((parts.first as Map<String, dynamic>)['text'] as String? ?? '')
        : '';

    return _parseSingleJsonResponse(rawText);
  }

  Future<String> _postOpenAiCompatible({
    required AiProviderType provider,
    required Uri uri,
    required String apiKey,
    required List<String> models,
    required String prompt,
    bool useAzureApiKeyHeader = false,
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (useAzureApiKeyHeader)
        'api-key': apiKey
      else
        'Authorization': 'Bearer $apiKey',
    };

    late http.Response response;
    for (var i = 0; i < models.length; i++) {
      final model = models[i];
      response = await _postJsonWithRetry(
        provider: provider,
        uri: uri,
        headers: headers,
        payload: {
          'model': model,
          'temperature': 0.1,
          'response_format': {'type': 'json_object'},
          'messages': [
            {
              'role': 'system',
              'content':
                  'You extract structured job application updates from emails and reply ONLY with valid JSON.',
            },
            {
              'role': 'user',
              'content': prompt,
            },
          ],
        },
      );

      if (response.statusCode == 200) break;
      final canFallback = i < models.length - 1 &&
          (response.statusCode == 404 ||
              response.body.toLowerCase().contains('model_not_found') ||
              response.body.toLowerCase().contains('unknown_model'));
      if (canFallback) {
        AppLogger.instance.warn(
          LogCategory.ai,
          '${provider.displayName} model "$model" unavailable (${response.statusCode}); falling back to "${models[i + 1]}".',
        );
        continue;
      }
      break;
    }

    if (response.statusCode != 200) {
      AppLogger.instance.error(
        LogCategory.ai,
        '${provider.displayName} API error (${response.statusCode}): ${response.body}',
      );
      throw Exception(
        '${provider.displayName} API error (${response.statusCode}): ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final choices = decoded['choices'] as List<dynamic>? ?? const [];
    if (choices.isEmpty) return '';
    final message =
        (choices.first as Map<String, dynamic>)['message'] as Map<String, dynamic>?;
    return (message?['content'] as String? ?? '').trim();
  }

  Future<AiEmailClassification> _classifySingleOpenAiCompatible({
    required GmailMessageData email,
    required AiProviderType provider,
    required Uri uri,
    required String apiKey,
    required List<String> models,
    bool useAzureApiKeyHeader = false,
  }) async {
    final rawText = await _postOpenAiCompatible(
      provider: provider,
      uri: uri,
      apiKey: apiKey,
      models: models,
      prompt: _buildSinglePrompt(email),
      useAzureApiKeyHeader: useAzureApiKeyHeader,
    );
    if (rawText.isEmpty) return classifyWithRules(email);
    return _parseSingleJsonResponse(rawText);
  }

  Future<Map<String, AiEmailClassification>> _classifyBatchOpenAiCompatible({
    required List<GmailMessageData> emails,
    required AiProviderType provider,
    required Uri uri,
    required String apiKey,
    required List<String> models,
    bool useAzureApiKeyHeader = false,
  }) async {
    final rawText = await _postOpenAiCompatible(
      provider: provider,
      uri: uri,
      apiKey: apiKey,
      models: models,
      prompt: _buildBatchPrompt(emails, wrapInItemsObject: true),
      useAzureApiKeyHeader: useAzureApiKeyHeader,
    );
    if (rawText.isEmpty) {
      return {for (final e in emails) e.id: classifyWithRules(e)};
    }
    return _parseBatchJsonResponse(rawText, emails);
  }

  Future<String> _postClaudeMessages({
    required String apiKey,
    required String prompt,
  }) async {
    final uri = Uri.https('api.anthropic.com', '/v1/messages');
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'x-api-key': apiKey,
      'anthropic-version': '2023-06-01',
    };
    const models = ['claude-haiku-4-5', 'claude-3-5-haiku-latest'];

    late http.Response response;
    for (var i = 0; i < models.length; i++) {
      final model = models[i];
      response = await _postJsonWithRetry(
        provider: AiProviderType.claude,
        uri: uri,
        headers: headers,
        payload: {
          'model': model,
          'max_tokens': 2048,
          'temperature': 0.1,
          'system':
              'You extract structured job application updates from emails and reply ONLY with valid JSON.',
          'messages': [
            {'role': 'user', 'content': prompt},
          ],
        },
      );

      if (response.statusCode == 200) break;
      final canFallback = i < models.length - 1 &&
          (response.statusCode == 404 ||
              response.body.toLowerCase().contains('not_found_error'));
      if (canFallback) {
        AppLogger.instance.warn(
          LogCategory.ai,
          'Claude model "$model" unavailable (${response.statusCode}); falling back to "${models[i + 1]}".',
        );
        continue;
      }
      break;
    }

    if (response.statusCode != 200) {
      AppLogger.instance.error(
        LogCategory.ai,
        'Claude (Anthropic) API error (${response.statusCode}): ${response.body}',
      );
      throw Exception(
        'Claude (Anthropic) API error (${response.statusCode}): ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final content = decoded['content'] as List<dynamic>? ?? const [];
    final buffer = StringBuffer();
    for (final block in content) {
      if (block is Map<String, dynamic> && block['type'] == 'text') {
        buffer.write(block['text'] as String? ?? '');
      }
    }
    return buffer.toString().trim();
  }

  Future<AiEmailClassification> _classifyWithClaude({
    required GmailMessageData email,
    required String apiKey,
  }) async {
    final rawText = await _postClaudeMessages(
      apiKey: apiKey,
      prompt: _buildSinglePrompt(email),
    );
    if (rawText.isEmpty) return classifyWithRules(email);
    return _parseSingleJsonResponse(rawText);
  }

  Future<Map<String, AiEmailClassification>> _classifyBatchWithClaude({
    required List<GmailMessageData> emails,
    required String apiKey,
  }) async {
    final rawText = await _postClaudeMessages(
      apiKey: apiKey,
      prompt: _buildBatchPrompt(emails, wrapInItemsObject: false),
    );
    if (rawText.isEmpty) {
      return {for (final e in emails) e.id: classifyWithRules(e)};
    }
    return _parseBatchJsonResponse(rawText, emails);
  }

  /// Offline keyword-based fallback classifier (no AI API required).
  static AiEmailClassification classifyWithRules(GmailMessageData email) {
    if (email.isSentOnly) {
      return const AiEmailClassification(
        isJobEmail: false,
        company: '',
        role: '',
        status: JobStatus.applied,
        summary: 'Outgoing sent message ignored',
        confidence: 0.9,
      );
    }

    final text = '${email.subject}\n${email.bodyText}'.toLowerCase();

    // Skip obvious job alert digests, surveys, talent-network promos, and newsletters.
    if (text.contains('jobs you might like') ||
        text.contains('new jobs matching') ||
        text.contains('job alert') ||
        text.contains('recommended jobs') ||
        text.contains('top job picks') ||
        text.contains('candidate experience survey') ||
        text.contains('application experience survey') ||
        text.contains('join our talent network') ||
        text.contains('join our talent community')) {
      return const AiEmailClassification(
        isJobEmail: false,
        company: '',
        role: '',
        status: JobStatus.applied,
        summary: 'Job alert digest or survey ignored',
        confidence: 0.9,
      );
    }

    JobStatus? status;
    String summary = email.subject;
    var matchedPhrases = <String>[];

    const offerPhrases = [
      'job offer',
      'pleased to offer',
      'excited to offer',
      'offer letter',
      'offer of employment',
      'formal offer',
    ];
    const rejectPhrases = [
      'unfortunately',
      'not be moving forward',
      'not moving forward',
      'will not be moving forward',
      "won't be moving forward",
      'decided not to move forward',
      'move forward with other',
      'moving forward with other',
      'pursuing other candidates',
      'other candidates',
      'other applicants',
      'decided not to proceed',
      'not be advancing',
      'unable to advance',
      'regret to inform',
      'no longer under consideration',
      'no longer being considered',
      'position has been filled',
      'filled the position',
      'role has been closed',
      'position has been cancelled',
      'not selected',
      'not a match',
      'unable to offer you',
    ];
    const interviewPhrases = [
      'interview',
      'phone screen',
      'technical screen',
      'hiring manager',
      'schedule a call',
      'speak with you',
      'chat with our team',
      'meet with',
      'calendly.com/',
      'goodtime.io/',
    ];
    const testPhrases = [
      'assessment',
      'coding challenge',
      'online test',
      'hackerrank',
      'codility',
      'codesignal',
      'coderpad',
      'qualified.io',
      'pymetrics',
      'hirevue',
      'take-home',
    ];
    const appliedPhrases = [
      'thank you for applying',
      'thanks for applying',
      'thank you for taking the time to apply',
      'thank you for submitting your application',
      'thanks for submitting your application',
      'application was sent',
      'application submitted',
      'application received',
      'application has been received',
      'received your application',
      'received your submission',
      'we received your resume',
    ];

    if (offerPhrases.any(text.contains)) {
      status = JobStatus.offer;
      summary = 'Job offer update received';
      matchedPhrases = offerPhrases;
    } else if (rejectPhrases.any(text.contains)) {
      status = JobStatus.rejected;
      summary = 'Application not moving forward';
      matchedPhrases = rejectPhrases;
    } else if (interviewPhrases.any(text.contains)) {
      status = JobStatus.interview;
      summary = 'Interview or call invitation';
      matchedPhrases = interviewPhrases;
    } else if (testPhrases.any(text.contains)) {
      status = JobStatus.test;
      summary = 'Assessment or test invitation';
      matchedPhrases = testPhrases;
    } else if (appliedPhrases.any(text.contains)) {
      status = JobStatus.applied;
      summary = 'Application confirmation received';
      matchedPhrases = appliedPhrases;
    }

    if (status == null) {
      return const AiEmailClassification(
        isJobEmail: false,
        company: '',
        role: '',
        status: JobStatus.applied,
        summary: 'Not a clear job application update',
        confidence: 0.4,
      );
    }

    final company = _guessCompanyFromSender(email.from, email.subject);
    final role = _guessRoleFromSubject(email.subject, company: company);
    final evidence = _extractMatchingSentence(email.bodyText, matchedPhrases);

    return AiEmailClassification(
      isJobEmail: true,
      company: company,
      role: role,
      status: status,
      summary: summary,
      evidenceQuote: evidence,
      confidence: 0.65,
    );
  }

  static String _extractMatchingSentence(
    String bodyText,
    List<String> phrases,
  ) {
    final normalized = bodyText.replaceAll(RegExp(r'\r\n?'), '\n').trim();
    if (normalized.isEmpty) return '';
    final segments = normalized.split(RegExp(r'\n+|(?<=[.!?])\s+'));
    for (final s in segments) {
      final lower = s.toLowerCase();
      if (phrases.any(lower.contains)) {
        final clean = s.replaceAll(RegExp(r'\s+'), ' ').trim();
        return clean.length > 200 ? '${clean.substring(0, 197)}...' : clean;
      }
    }
    return '';
  }

  static String _guessCompanyFromSender(String from, String subject) {
    final displayMatch = RegExp(r'^"?([^"<]+)"?\s*<').firstMatch(from);
    if (displayMatch != null) {
      final rawName = displayMatch.group(1)!.trim();
      final cleaned = rawName
          .replaceAll(
            RegExp(
              r'\bvia\s+(greenhouse|lever|workday|smartrecruiters|ashby|icims|linkedin|indeed|workable|rippling)\b',
              caseSensitive: false,
            ),
            '',
          )
          .replaceAll(
            RegExp(
              r'\b(recruiting|recruitment|talent acquisition|talent|careers|jobs|hr|hiring team|team|no-reply|noreply|notifications)\b',
              caseSensitive: false,
            ),
            '',
          )
          .replaceAll(RegExp(r'\s+'), ' ')
          .replaceAll(RegExp(r'^[\s\-–|:]+|[\s\-–|:]+$'), '')
          .trim();
      if (cleaned.isNotEmpty) return cleaned;
    }

    final domainMatch = RegExp(r'@([a-zA-Z0-9-]+)\.').firstMatch(from);
    if (domainMatch != null) {
      final domain = domainMatch.group(1)!;
      if (!{
        'gmail',
        'yahoo',
        'outlook',
        'greenhouse',
        'greenhouse-mail',
        'lever',
        'workday',
        'myworkday',
        'linkedin',
        'indeed',
        'smartrecruiters',
        'ashbyhq',
        'icims',
        'workablemail',
      }.contains(domain.toLowerCase())) {
        return domain[0].toUpperCase() + domain.substring(1);
      }
    }

    final atMatch = RegExp(r'\bat\s+([A-Z][A-Za-z0-9& .]{1,30})').firstMatch(subject);
    if (atMatch != null) {
      return atMatch.group(1)!.trim();
    }

    return 'Unknown Company';
  }

  static String _guessRoleFromSubject(
    String subject, {
    String company = '',
  }) {
    final cleanedSubject = subject.replaceAll(
      RegExp(
        r'\b(?:thank you|thanks)\s+for\s+(?:taking\s+the\s+time\s+to\s+)?(?:applying|submitting)(?:\s+(?:to|for))?',
        caseSensitive: false,
      ),
      'application for',
    );
    final specificMatch = RegExp(
      r'\b(?:application|applied|interview(?:ing)?|assessment|role|position)\s+for\s+(?:the\s+)?([^–\-|,\n]{3,60})',
      caseSensitive: false,
    ).firstMatch(cleanedSubject);
    final rawRole = specificMatch?.group(1) ??
        RegExp(r'\bfor\s+(?:the\s+)?([^–\-|,\n]{3,55})', caseSensitive: false)
            .firstMatch(cleanedSubject)
            ?.group(1);
    if (rawRole != null) {
      final trimmed = rawRole
          .replaceFirst(
            RegExp(r'^(?:applying|applied)\s+(?:for|to)\s+(?:the\s+)?',
                caseSensitive: false),
            '',
          )
          .replaceFirst(RegExp(r'\s+(?:at|with)\s+[A-Z].*$'), '')
          .replaceFirst(RegExp(r'\s+(?:position|role)$', caseSensitive: false), '')
          .trim();
      if (company.isNotEmpty &&
          trimmed.toLowerCase() == company.trim().toLowerCase()) {
        return 'General Role';
      }
      return JobApplication.sanitizeRole(trimmed);
    }
    return 'General Role';
  }

  /// Deterministically extracts meeting/assessment links, applicant portal URLs,
  /// human recruiter contacts, and relative deadlines so all AI providers &
  /// Basic Mode surface actionable details reliably without hallucinating links.
  static const _monthNames = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };

  /// Finds the earliest date written in [text] (e.g. "by Saturday, December
  /// 12 at 11:59 PM", "Dec 12, 2026", "12/12") that falls between the day the
  /// email arrived and 60 days later. Without a time, 11:59 PM is assumed.
  static DateTime? findDeadlineInText(String text, DateTime sent) {
    final lower = text.toLowerCase();
    final earliest = DateTime(sent.year, sent.month, sent.day);
    final latest = sent.add(const Duration(days: 60));
    final candidates = <DateTime>[];

    DateTime? build(int month, int day, int? year, int end) {
      if (month < 1 || month > 12 || day < 1 || day > 31) return null;
      var hour = 23, minute = 59;
      final tail = lower.substring(end, math.min(lower.length, end + 40));
      final t = RegExp(r'(\d{1,2})(?::(\d{2}))?\s*(a\.?m\.?|p\.?m\.?)')
          .firstMatch(tail);
      if (t != null) {
        hour = int.parse(t.group(1)!) % 12;
        minute = int.tryParse(t.group(2) ?? '') ?? 0;
        if (t.group(3)!.startsWith('p')) hour += 12;
      }
      final y = year == null ? sent.year : (year < 100 ? 2000 + year : year);
      var date = DateTime(y, month, day, hour, minute);
      if (date.month != month) return null; // e.g. Feb 31
      if (year == null && date.isBefore(earliest)) {
        date = DateTime(y + 1, month, day, hour, minute);
      }
      return date;
    }

    final named = RegExp(
      r'\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+(\d{1,2})(?:st|nd|rd|th)?\b(?:,?\s*(\d{4}))?',
    );
    for (final m in named.allMatches(lower)) {
      final d = build(_monthNames[m.group(1)]!, int.parse(m.group(2)!),
          int.tryParse(m.group(3) ?? ''), m.end);
      if (d != null) candidates.add(d);
    }
    final numeric = RegExp(r'\b(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?\b');
    for (final m in numeric.allMatches(lower)) {
      final d = build(int.parse(m.group(1)!), int.parse(m.group(2)!),
          int.tryParse(m.group(3) ?? ''), m.end);
      if (d != null) candidates.add(d);
    }

    candidates.removeWhere((d) => d.isBefore(earliest) || d.isAfter(latest));
    if (candidates.isEmpty) return null;
    candidates.sort();
    return candidates.first;
  }

  static AiEmailClassification enrichWithEmailDetails(
    AiEmailClassification base,
    GmailMessageData email,
  ) {
    if (!base.isJobEmail) return base;

    final urlMatches = RegExp(
      r'https?://[^\s<>")]+',
      caseSensitive: false,
    ).allMatches(email.bodyText).map((m) {
      var u = m.group(0)!;
      while (u.endsWith('.') || u.endsWith(',') || u.endsWith(';')) {
        u = u.substring(0, u.length - 1);
      }
      return u;
    }).toList();

    String? detectedMeeting = base.meetingUrl;
    String? detectedPortal = base.portalUrl;

    for (final url in urlMatches) {
      final lower = url.toLowerCase();
      if (lower.contains('unsubscribe') ||
          lower.contains('privacy-policy') ||
          lower.contains('linkedin.com/legal')) {
        continue;
      }
      if (detectedMeeting == null &&
          (lower.contains('zoom.us') ||
              lower.contains('meet.google.com') ||
              lower.contains('teams.microsoft.com') ||
              lower.contains('webex.com') ||
              lower.contains('calendly.com') ||
              lower.contains('goodtime.io') ||
              lower.contains('hackerrank.com') ||
              lower.contains('codility.com') ||
              lower.contains('codesignal.com') ||
              lower.contains('coderpad.io') ||
              lower.contains('qualified.io') ||
              lower.contains('hirevue.com') ||
              lower.contains('modernhire.com') ||
              lower.contains('sparkhire.com') ||
              lower.contains('karat.com'))) {
        detectedMeeting = url;
      } else if (detectedPortal == null &&
          (lower.contains('myworkdayjobs.com') ||
              lower.contains('greenhouse.io') ||
              lower.contains('lever.co') ||
              lower.contains('ashbyhq.com') ||
              lower.contains('smartrecruiters.com') ||
              lower.contains('icims.com') ||
              lower.contains('bamboohr.com') ||
              lower.contains('taleo.net') ||
              lower.contains('/candidate') ||
              lower.contains('/application'))) {
        detectedPortal = url;
      }
    }

    String? detectedRecruiterEmail = base.recruiterEmail;
    String? detectedRecruiterName = base.recruiterName;

    final fromMatch = RegExp(
      r'^(?:"?([^"<]+)"?\s*)?<?([a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,})>?$',
    ).firstMatch(email.from.trim());
    if (fromMatch != null) {
      final rawName = (fromMatch.group(1) ?? '').trim();
      final rawEmail = (fromMatch.group(2) ?? '').trim();
      final lowerEmail = rawEmail.toLowerCase();
      final lowerName = rawName.toLowerCase();
      final isAutomated = lowerEmail.contains('noreply') ||
          lowerEmail.contains('no-reply') ||
          lowerEmail.contains('donotreply') ||
          lowerEmail.contains('do-not-reply') ||
          lowerEmail.contains('notifications') ||
          lowerEmail.contains('greenhouse-mail.io') ||
          lowerEmail.contains('workday.com') ||
          lowerEmail.contains('myworkday.com') ||
          lowerEmail.contains('icims.com') ||
          lowerEmail.contains('smartrecruiters.com') ||
          lowerEmail.startsWith('careers@') ||
          lowerEmail.startsWith('jobs@') ||
          lowerEmail.startsWith('talent@') ||
          lowerEmail.startsWith('recruiting@') ||
          lowerEmail.startsWith('auto@') ||
          lowerEmail.startsWith('updates@') ||
          lowerEmail.startsWith('mailer@') ||
          lowerName.contains('recruiting team') ||
          lowerName.contains('talent acquisition');

      if (!isAutomated) {
        detectedRecruiterEmail ??= rawEmail;
        if (rawName.isNotEmpty &&
            !rawName.toLowerCase().contains(base.company.toLowerCase())) {
          detectedRecruiterName ??= rawName;
        }
      }
    }

    DateTime? detectedDeadline = base.nextDeadline;
    String? detectedDeadlineLabel = base.deadlineLabel;
    final isAction =
        base.status == JobStatus.test || base.status == JobStatus.interview;

    // A date written without a year ("Saturday, Dec 12") is sometimes given
    // the wrong year by the AI, which puts it in the past and hides it.
    if (detectedDeadline != null) {
      final sent = email.receivedAt;
      final d = detectedDeadline;
      if (d.isBefore(sent.subtract(const Duration(days: 1)))) {
        var fixed = DateTime(sent.year, d.month, d.day, d.hour, d.minute);
        if (fixed.isBefore(sent.subtract(const Duration(days: 1)))) {
          fixed = DateTime(sent.year + 1, d.month, d.day, d.hour, d.minute);
        }
        detectedDeadline =
            fixed.difference(sent).inDays <= 120 ? fixed : null;
      }
    }

    // The AI found no date: look for one written in the email itself.
    if (detectedDeadline == null && isAction) {
      final found = findDeadlineInText(
        '${email.subject}\n${email.bodyText}',
        email.receivedAt,
      );
      if (found != null) {
        detectedDeadline = found;
        detectedDeadlineLabel ??=
            base.status == JobStatus.test ? 'Assessment due' : 'Interview';
      }
    }

    if (detectedDeadline == null &&
        (base.status == JobStatus.test || base.status == JobStatus.interview)) {
      final lowerBody = email.bodyText.toLowerCase();
      final hoursMatch =
          RegExp(r'within\s+(\d{1,3})\s+hours?').firstMatch(lowerBody);
      final daysMatch =
          RegExp(r'within\s+(\d{1,2})\s+days?').firstMatch(lowerBody);
      if (hoursMatch != null) {
        final h = int.tryParse(hoursMatch.group(1)!);
        if (h != null && h > 0 && h <= 336) {
          detectedDeadline = email.receivedAt.add(Duration(hours: h));
          detectedDeadlineLabel ??=
              base.status == JobStatus.test ? 'Assessment due' : 'Interview action';
        }
      } else if (daysMatch != null) {
        final d = int.tryParse(daysMatch.group(1)!);
        if (d != null && d > 0 && d <= 30) {
          detectedDeadline = email.receivedAt.add(Duration(days: d));
          detectedDeadlineLabel ??=
              base.status == JobStatus.test ? 'Assessment due' : 'Reply deadline';
        }
      }
    }

    return base.copyWith(
      nextDeadline: detectedDeadline,
      deadlineLabel: detectedDeadlineLabel,
      meetingUrl: detectedMeeting,
      recruiterName: detectedRecruiterName,
      recruiterEmail: detectedRecruiterEmail,
      portalUrl: detectedPortal,
    );
  }
}
