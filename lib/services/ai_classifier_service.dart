import 'dart:async';
import 'dart:convert';
import 'dart:io';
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
      return v.isEmpty ? null : v;
    }

    return AiEmailClassification(
      isJobEmail: json['isJobEmail'] == true,
      company: (json['company'] as String? ?? '').trim(),
      role: (json['role'] as String? ?? '').trim(),
      status: JobStatus.fromString(json['status'] as String?),
      summary: (json['summary'] as String? ?? '').trim(),
      evidenceQuote: (json['evidence'] as String? ??
              json['evidenceQuote'] as String? ??
              '')
          .trim(),
      nextDeadline: parsedDeadline,
      deadlineLabel: cleanOpt('deadlineLabel'),
      meetingUrl: cleanOpt('meetingUrl'),
      recruiterName: cleanOpt('recruiterName'),
      recruiterEmail: cleanOpt('recruiterEmail'),
      portalUrl: cleanOpt('portalUrl'),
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

/// Classifies candidate job emails using the configured AI API (Gemini active
/// first; ChatGPT, Claude, and Copilot listed for future activation) or the
/// offline rule-based fallback.
class AiClassifierService {
  final http.Client _client;

  AiClassifierService({http.Client? client})
      : _client = client ?? http.Client();

  Future<AiEmailClassification> classifyEmail({
    required GmailMessageData email,
    required AiProviderType provider,
    required String apiKey,
  }) async {
    switch (provider) {
      case AiProviderType.gemini:
        if (apiKey.trim().isEmpty) {
          throw const AiConfigurationException(
            'Gemini API key is missing. Add your free Gemini key in Settings or switch to Basic Mode (No AI).',
          );
        }
        final res = await _classifyWithGemini(email: email, apiKey: apiKey.trim());
        return enrichWithEmailDetails(res, email);
      case AiProviderType.rulesOnly:
        return enrichWithEmailDetails(classifyWithRules(email), email);
      case AiProviderType.chatgpt:
      case AiProviderType.claude:
      case AiProviderType.copilot:
        throw AiConfigurationException(
          '${provider.displayName} connector is listed and ready for a future update. For now, please select Google Gemini (free tier) or Basic Mode in Settings.',
        );
    }
  }

  /// Classifies a batch of up to ~8 candidate emails in a single Gemini call
  /// to stay well below free-tier RPM limits and dramatically speed up scans.
  Future<Map<String, AiEmailClassification>> classifyEmailBatch({
    required List<GmailMessageData> emails,
    required AiProviderType provider,
    required String apiKey,
  }) async {
    if (emails.isEmpty) return {};
    if (emails.length == 1) {
      final single = await classifyEmail(
        email: emails.first,
        provider: provider,
        apiKey: apiKey,
      );
      return {emails.first.id: single};
    }

    switch (provider) {
      case AiProviderType.gemini:
        if (apiKey.trim().isEmpty) {
          throw const AiConfigurationException(
            'Gemini API key is missing. Add your free Gemini key in Settings or switch to Basic Mode (No AI).',
          );
        }
        final batch = await _classifyBatchWithGemini(
          emails: emails,
          apiKey: apiKey.trim(),
        );
        return {
          for (final e in emails)
            if (batch[e.id] != null)
              e.id: enrichWithEmailDetails(batch[e.id]!, e),
        };
      case AiProviderType.rulesOnly:
        return {
          for (final e in emails)
            e.id: enrichWithEmailDetails(classifyWithRules(e), e),
        };
      case AiProviderType.chatgpt:
      case AiProviderType.claude:
      case AiProviderType.copilot:
        throw AiConfigurationException(
          '${provider.displayName} connector is listed and ready for a future update. For now, please select Google Gemini (free tier) or Basic Mode in Settings.',
        );
    }
  }

  Future<Map<String, AiEmailClassification>> _classifyBatchWithGemini({
    required List<GmailMessageData> emails,
    required String apiKey,
  }) async {
    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/gemini-3.5-flash-lite:generateContent',
    );

    final itemsBuffer = StringBuffer();
    for (final email in emails) {
      final snippet = email.bodyText.length > 1600
          ? email.bodyText.substring(0, 1600)
          : email.bodyText;
      itemsBuffer.writeln('---');
      itemsBuffer.writeln('id: ${email.id}');
      itemsBuffer.writeln('From: ${email.from}');
      itemsBuffer.writeln('Subject: ${email.subject}');
      itemsBuffer.writeln('Date: ${email.receivedAt.toIso8601String()}');
      itemsBuffer.writeln('Body: $snippet');
    }

    final prompt = '''
You are a precise job-application email parser.
Analyze each email below and return ONLY a valid JSON array with one object per email, using these exact keys:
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
]

Rules:
- Set "isJobEmail" to true ONLY if the email confirms a job application you submitted OR is an update/reply from a company/recruiter about a job you applied to.
- Set "isJobEmail" to false for job alert digests, newsletters, promotional emails, or recruiter cold outreach for jobs you did not apply to.
- "status" definitions:
  - "applied": confirmation that your application was received/submitted.
  - "test": invitation or link to an online test, coding challenge, assessment, or take-home assignment.
  - "interview": invitation to a recruiter screen, phone call, technical/behavioral interview, or scheduling next steps.
  - "offer": formal or verbal job offer.
  - "rejected": application declined, not selected, "move forward with other candidates", "not moving forward", or "position filled".
- IMPORTANT: Many rejection emails start politely with "Thank you for applying" or "Thank you for taking the time to apply". If the email also says "unfortunately", "move forward with other candidates", "not moving forward", "not selected", or "decided not to proceed", ALWAYS classify status as "rejected", NEVER "applied".
- "company": clean company name (e.g. "BlackRock", "Stripe").
- "role": job title if mentioned, otherwise "General Role".
- "summary": max 12 words describing what happened.
- "evidence": exact short sentence or line quoted from the email showing why it got that status (especially for rejections/interviews/offers), or "".
- "deadlineIso": ISO-8601 date/time if an interview time or test deadline is given, else "".
- "deadlineLabel": short label e.g. "Coding test due" or "Recruiter call", else "".
- "meetingUrl": Zoom / Meet / Teams / assessment URL if present, else "".
- "recruiterName": human recruiter name if mentioned, else "".
- "recruiterEmail": recruiter email if not a noreply address, else "".
- "portalUrl": applicant portal link (Workday, Greenhouse, Lever, etc.) if present, else "".

Emails:
$itemsBuffer
''';

    final response = await _postGeminiWithRetry(
      uri: uri,
      apiKey: apiKey,
      prompt: prompt,
    );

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

    final cleaned = rawText
        .replaceAll(RegExp(r'^```json\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^```\s*', multiLine: true), '')
        .replaceAll(RegExp(r'```$', multiLine: true), '')
        .trim();

    final parsed = jsonDecode(cleaned);
    if (parsed is! List) {
      throw const FormatException('Expected JSON array from batch Gemini response.');
    }

    final results = <String, AiEmailClassification>{};
    for (final item in parsed) {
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

  Future<http.Response> _postGeminiWithRetry({
    required Uri uri,
    required String apiKey,
    required String prompt,
  }) async {
    final requestBody = jsonEncode({
      'contents': [
        {
          'parts': [
            {'text': prompt},
          ],
        }
      ],
      'generationConfig': {
        'temperature': 0.1,
        'responseMimeType': 'application/json',
      },
    });

    late http.Response response;
    const maxAttempts = 4;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        response = await _client
            .post(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': apiKey,
              },
              body: requestBody,
            )
            .timeout(const Duration(seconds: 30));
      } on SocketException catch (e) {
        if (attempt == maxAttempts) rethrow;
        final waitSec = attempt * 2;
        AppLogger.instance.warn(
          LogCategory.ai,
          'Gemini socket error (${e.message}); retrying in ${waitSec}s...',
        );
        await Future<void>.delayed(Duration(seconds: waitSec));
        continue;
      } on http.ClientException catch (e) {
        if (attempt == maxAttempts) rethrow;
        final waitSec = attempt * 2;
        AppLogger.instance.warn(
          LogCategory.ai,
          'Gemini connection interrupted (${e.message}); retrying in ${waitSec}s...',
        );
        await Future<void>.delayed(Duration(seconds: waitSec));
        continue;
      } on TimeoutException {
        if (attempt == maxAttempts) rethrow;
        final waitSec = attempt * 2;
        AppLogger.instance.warn(
          LogCategory.ai,
          'Gemini request timed out; retrying in ${waitSec}s...',
        );
        await Future<void>.delayed(Duration(seconds: waitSec));
        continue;
      }

      if (response.statusCode == 200) break;
      if ((response.statusCode == 429 || response.statusCode == 503) &&
          attempt < maxAttempts) {
        final waitSeconds = attempt * 4;
        AppLogger.instance.warn(
          LogCategory.ai,
          'Gemini rate-limited (${response.statusCode}); retrying in ${waitSeconds}s...',
        );
        await Future<void>.delayed(Duration(seconds: waitSeconds));
        continue;
      }
      break;
    }

    if (response.statusCode != 200) {
      AppLogger.instance.error(
        LogCategory.ai,
        'Gemini API error (${response.statusCode}): ${response.body}',
      );
      throw Exception(
        'Gemini API error (${response.statusCode}): ${response.body}',
      );
    }

    return response;
  }

  Future<AiEmailClassification> _classifyWithGemini({
    required GmailMessageData email,
    required String apiKey,
  }) async {
    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/gemini-3.5-flash-lite:generateContent',
    );

    final prompt = '''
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

Rules:
- Set "isJobEmail" to true ONLY if this email is a confirmation of a job application you submitted OR an update/reply from a company/recruiter about a job application you applied to.
- Set "isJobEmail" to false for job alert digests, newsletters, LinkedIn promotional emails, recruiter cold outreach for jobs you did not apply to, or unrelated emails.
- "status" definitions:
  - "applied": confirmation that your application was received/submitted.
  - "test": invitation or link to an online test, coding challenge, assessment, or take-home assignment.
  - "interview": invitation to a recruiter screen, phone call, technical/behavioral interview, or scheduling next steps.
  - "offer": formal or verbal job offer.
  - "rejected": application declined, not moving forward, or position filled.
- "company": clean company name (e.g. "Stripe", not "Stripe Recruiting Team").
- "role": job title if mentioned, otherwise "General Role".
- "summary": max 12 words describing what happened (e.g. "Invited to 30-min recruiter call next week").
- "evidence": copy one exact short sentence/line from the email proving this status (especially why it was rejected or invited), or "".
- "deadlineIso": ISO-8601 date/time if an interview time or test deadline is given, else "".
- "deadlineLabel": short label e.g. "Coding test due" or "Recruiter call", else "".
- "meetingUrl": Zoom / Meet / Teams / assessment URL if present, else "".
- "recruiterName": human recruiter name if mentioned, else "".
- "recruiterEmail": recruiter email if not a noreply address, else "".
- "portalUrl": applicant portal link (Workday, Greenhouse, Lever, etc.) if present, else "".
- "confidence": 0.0 to 1.0.

Email details:
From: ${email.from}
Subject: ${email.subject}
Date: ${email.receivedAt.toIso8601String()}
Body: ${email.bodyText}
''';

    final response = await _postGeminiWithRetry(
      uri: uri,
      apiKey: apiKey,
      prompt: prompt,
    );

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

    final cleaned = rawText
        .replaceAll(RegExp(r'^```json\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^```\s*', multiLine: true), '')
        .replaceAll(RegExp(r'```$', multiLine: true), '')
        .trim();

    final parsedJson = jsonDecode(cleaned) as Map<String, dynamic>;
    return AiEmailClassification.fromJson(parsedJson);
  }

  /// Offline keyword-based fallback classifier (no AI API required).
  static AiEmailClassification classifyWithRules(GmailMessageData email) {
    final text = '${email.subject} ${email.bodyText}'.toLowerCase();

    // Skip obvious job alert digests / newsletters.
    if (text.contains('jobs you might like') ||
        text.contains('new jobs matching') ||
        text.contains('job alert') ||
        text.contains('recommended jobs') ||
        text.contains('top job picks')) {
      return const AiEmailClassification(
        isJobEmail: false,
        company: '',
        role: '',
        status: JobStatus.applied,
        summary: 'Job alert digest ignored',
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
    ];
    const rejectPhrases = [
      'unfortunately',
      'not be moving forward',
      'not moving forward',
      'decided not to move forward',
      'move forward with other',
      'pursuing other candidates',
      'other candidates',
      'other applicants',
      'decided not to proceed',
      'position has been filled',
      'not selected',
    ];
    const interviewPhrases = [
      'interview',
      'schedule a call',
      'speak with you',
      'chat with our team',
      'meet with',
    ];
    const testPhrases = [
      'assessment',
      'coding challenge',
      'online test',
      'hackerrank',
      'codility',
      'codesignal',
      'take-home',
    ];
    const appliedPhrases = [
      'thank you for applying',
      'thanks for applying',
      'application was sent',
      'application received',
      'received your application',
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
    final role = _guessRoleFromSubject(email.subject);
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
    final normalized = bodyText.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.isEmpty) return '';
    final sentences = normalized.split(RegExp(r'(?<=[.!?])\s+'));
    for (final s in sentences) {
      final lower = s.toLowerCase();
      if (phrases.any(lower.contains)) {
        final clean = s.trim();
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
            RegExp(r'\b(recruiting|talent|careers|jobs|hr|team|no-reply|noreply)\b',
                caseSensitive: false),
            '',
          )
          .trim();
      if (cleaned.isNotEmpty) return cleaned;
    }

    final domainMatch = RegExp(r'@([a-zA-Z0-9-]+)\.').firstMatch(from);
    if (domainMatch != null) {
      final domain = domainMatch.group(1)!;
      if (!{'gmail', 'yahoo', 'outlook', 'greenhouse', 'lever', 'workday', 'linkedin'}
          .contains(domain.toLowerCase())) {
        return domain[0].toUpperCase() + domain.substring(1);
      }
    }

    final atMatch = RegExp(r'\bat\s+([A-Z][A-Za-z0-9& ]{1,30})').firstMatch(subject);
    if (atMatch != null) {
      return atMatch.group(1)!.trim();
    }

    return 'Unknown Company';
  }

  static String _guessRoleFromSubject(String subject) {
    final forMatch =
        RegExp(r'\bfor\s+(?:the\s+)?([^–\-|]{3,45})', caseSensitive: false)
            .firstMatch(subject);
    if (forMatch != null) {
      return forMatch.group(1)!.trim();
    }
    return 'General Role';
  }

  /// Deterministically extracts meeting/assessment links, applicant portal URLs,
  /// human recruiter contacts, and relative deadlines so both Gemini & Basic Mode
  /// surface actionable details reliably without hallucinating links.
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
      if (detectedMeeting == null &&
          (lower.contains('zoom.us') ||
              lower.contains('meet.google.com') ||
              lower.contains('teams.microsoft.com') ||
              lower.contains('webex.com') ||
              lower.contains('hackerrank.com') ||
              lower.contains('codility.com') ||
              lower.contains('codesignal.com') ||
              lower.contains('hirevue.com') ||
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
          lowerEmail.startsWith('careers@') ||
          lowerEmail.startsWith('jobs@') ||
          lowerEmail.startsWith('talent@') ||
          lowerEmail.startsWith('recruiting@') ||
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
