import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

/// Thrown when Gmail returns HTTP 429 or 403 rateLimitExceeded after retries.
class GmailRateLimitException implements Exception {
  final String message;
  const GmailRateLimitException(this.message);

  @override
  String toString() => message;
}

/// Decoded email data fetched from Gmail API (read-only).
class GmailMessageData {
  final String id;
  final String threadId;
  final String subject;
  final String from;
  final String snippet;
  final String bodyText;
  final DateTime receivedAt;
  final String internalDateMs;
  final bool isSentOnly;

  const GmailMessageData({
    required this.id,
    required this.threadId,
    required this.subject,
    required this.from,
    required this.snippet,
    required this.bodyText,
    required this.receivedAt,
    required this.internalDateMs,
    this.isSentOnly = false,
  });
}

/// Read-only Gmail API client with rolling-window search and lightweight
/// pre-filtering before AI classification.
class GmailService {
  final http.Client _client;
  final Duration initialRetryDelay;

  GmailService({
    http.Client? client,
    this.initialRetryDelay = const Duration(seconds: 2),
  }) : _client = client ?? http.Client();

  static bool isRateLimitResponse(http.Response response) {
    if (response.statusCode == 429) return true;
    if (response.statusCode != 403) return false;
    final lower = response.body.toLowerCase();
    return lower.contains('ratelimitexceeded') ||
        lower.contains('userratelimitexceeded') ||
        lower.contains('quotaexceeded') ||
        lower.contains('rate_limit_exceeded');
  }

  Map<String, String> _headers(String accessToken) => {
        'Authorization': 'Bearer $accessToken',
      };

  /// Builds a Gmail `q` search query starting 1 day before [effectiveStartDate]
  /// to eliminate timezone boundary misses; exact local-date filtering is
  /// applied after reading `internalDate`.
  static String buildGmailQuery(DateTime effectiveStartDate) {
    final queryDate = DateTime(
      effectiveStartDate.year,
      effectiveStartDate.month,
      effectiveStartDate.day,
    ).subtract(const Duration(days: 1));
    final y = queryDate.year.toString().padLeft(4, '0');
    final m = queryDate.month.toString().padLeft(2, '0');
    final d = queryDate.day.toString().padLeft(2, '0');
    return 'after:$y/$m/$d -in:chats -in:drafts -in:spam -in:trash -category:social -category:forums';
  }

  /// Lists Gmail message IDs inside the rolling date window.
  Future<List<String>> listMessageIds({
    required String accessToken,
    required DateTime effectiveStartDate,
    int maxMessages = 300,
  }) async {
    final query = buildGmailQuery(effectiveStartDate);
    final ids = <String>[];
    String? pageToken;

    while (ids.length < maxMessages) {
      final remaining = maxMessages - ids.length;
      final pageSize = remaining > 100 ? 100 : remaining;
      final params = <String, String>{
        'q': query,
        'maxResults': pageSize.toString(),
        'pageToken': ?pageToken,
      };
      final uri = Uri.https(
        'gmail.googleapis.com',
        '/gmail/v1/users/me/messages',
        params,
      );
      final response = await _client.get(uri, headers: _headers(accessToken));
      if (response.statusCode != 200) {
        throw Exception(
          'Gmail search failed (${response.statusCode}): ${response.body}',
        );
      }

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final messages = decoded['messages'] as List<dynamic>? ?? const [];
      for (final item in messages) {
        if (item is Map<String, dynamic> && item['id'] is String) {
          ids.add(item['id'] as String);
        }
      }

      pageToken = decoded['nextPageToken'] as String?;
      if (pageToken == null || pageToken.isEmpty || messages.isEmpty) {
        break;
      }
    }

    return ids;
  }

  /// Fetches full message headers and readable text snippet for a single email.
  Future<GmailMessageData> fetchMessage({
    required String accessToken,
    required String messageId,
  }) async {
    final uri = Uri.https(
      'gmail.googleapis.com',
      '/gmail/v1/users/me/messages/$messageId',
      {'format': 'full'},
    );
    late http.Response response;
    const maxAttempts = 4;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        response = await _client
            .get(uri, headers: _headers(accessToken))
            .timeout(const Duration(seconds: 20));
      } on SocketException {
        if (attempt == maxAttempts) rethrow;
        await Future<void>.delayed(initialRetryDelay * attempt);
        continue;
      } on http.ClientException {
        if (attempt == maxAttempts) rethrow;
        await Future<void>.delayed(initialRetryDelay * attempt);
        continue;
      } on TimeoutException {
        if (attempt == maxAttempts) rethrow;
        await Future<void>.delayed(initialRetryDelay * attempt);
        continue;
      }

      if (response.statusCode == 200) break;
      if (isRateLimitResponse(response) && attempt < maxAttempts) {
        final retryAfterRaw = response.headers['retry-after'];
        final retryAfterSec =
            int.tryParse(retryAfterRaw ?? '')?.clamp(1, 20) ?? 0;
        final waitDuration = retryAfterSec > 0
            ? Duration(seconds: retryAfterSec)
            : initialRetryDelay * (attempt * 2);
        if (waitDuration > Duration.zero) {
          await Future<void>.delayed(waitDuration);
        }
        continue;
      }
      break;
    }
    if (response.statusCode != 200) {
      if (isRateLimitResponse(response)) {
        throw GmailRateLimitException(
          'Gmail rate limit exceeded reading email $messageId (${response.statusCode}): ${response.body}',
        );
      }
      throw Exception(
        'Failed to read email $messageId (${response.statusCode}): ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final threadId = decoded['threadId'] as String? ?? '';
    final labelIds = (decoded['labelIds'] as List<dynamic>? ?? const [])
        .map((e) => e.toString().toUpperCase())
        .toSet();
    final isSentOnly =
        labelIds.contains('SENT') && !labelIds.contains('INBOX');
    final snippet = _unescapeHtml(decoded['snippet'] as String? ?? '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final internalDateMs = decoded['internalDate'] as String? ?? '0';
    final millis = int.tryParse(internalDateMs) ?? 0;
    final receivedAt = millis > 0
        ? DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true).toLocal()
        : DateTime.now();

    final payload = decoded['payload'] as Map<String, dynamic>? ?? const {};
    final headers = payload['headers'] as List<dynamic>? ?? const [];

    String subject = '(No subject)';
    String from = '';
    for (final header in headers) {
      if (header is Map<String, dynamic>) {
        final name = (header['name'] as String? ?? '').toLowerCase();
        final value = header['value'] as String? ?? '';
        if (name == 'subject' && value.trim().isNotEmpty) {
          subject = _unescapeHtml(value.trim())
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
        } else if (name == 'from') {
          from = _unescapeHtml(value.trim())
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
        }
      }
    }

    final extractedBody = _extractBodyText(payload);
    final bodyText = extractedBody.isNotEmpty ? extractedBody : snippet;
    final trimmedBody = _trimPreservingHeadAndTail(bodyText, maxChars: 4000);

    return GmailMessageData(
      id: messageId,
      threadId: threadId,
      subject: subject,
      from: from,
      snippet: snippet,
      bodyText: trimmedBody,
      receivedAt: receivedAt,
      internalDateMs: internalDateMs,
      isSentOnly: isSentOnly,
    );
  }

  /// Fetches a small batch of Gmail messages concurrently to speed up initial scans.
  Future<List<GmailMessageData>> fetchMessagesBatch({
    required String accessToken,
    required List<String> messageIds,
  }) {
    return Future.wait(
      messageIds.map(
        (id) => fetchMessage(accessToken: accessToken, messageId: id),
      ),
    );
  }

  /// Fast, zero-cost pre-filter so obvious non-job emails, outgoing self-sent
  /// messages, and job alert digests are fingerprinted as ignored without
  /// calling the AI API.
  static bool looksPotentiallyJobRelated(
    GmailMessageData msg, {
    Set<String> trackedThreadIds = const {},
  }) {
    if (msg.isSentOnly) {
      return false;
    }

    if (trackedThreadIds.contains(msg.threadId)) {
      return true;
    }

    final lowerSubject = msg.subject.toLowerCase();
    final lowerFrom = msg.from.toLowerCase();
    final haystack =
        '$lowerSubject $lowerFrom ${msg.snippet} ${msg.bodyText}'.toLowerCase();

    const headerDigestSignals = [
      'jobalerts-noreply@linkedin.com',
      'jobs-listings@linkedin.com',
      'notifications-noreply@linkedin.com',
      'newsletters-noreply@linkedin.com',
      'messages-noreply@linkedin.com',
      'jobs you might like',
      'new jobs matching',
      'job alert',
      'recommended jobs',
      'top job picks',
      'jobs matching your',
      'similar jobs to',
      'viewed your profile',
      'appeared in',
      'search appearances',
      'linkedin learning',
      'weekly job digest',
      'daily job alert',
      'new openings for you',
      'how was your application experience',
      'candidate experience survey',
      'application experience survey',
      'join our talent community',
      'join our talent network',
      'welcome to our talent network',
      'password reset',
      'reset your password',
      'verification code',
      'one-time passcode',
      'two-factor authentication',
      '% off',
      'promo code',
      'coupon',
      'order confirmation',
      'has shipped',
      'your receipt',
      'bank statement',
    ];
    for (final signal in headerDigestSignals) {
      if (lowerFrom.contains(signal) || lowerSubject.contains(signal)) {
        return false;
      }
    }

    const bodyDigestSignals = [
      'unsubscribe from job alerts',
      'manage your job alerts',
      'create a job alert',
      'edit your job alert',
    ];
    for (final signal in bodyDigestSignals) {
      if (haystack.contains(signal)) {
        return false;
      }
    }

    const keywords = [
      'thank you for applying',
      'thanks for applying',
      'thank you for taking the time to apply',
      'thank you for submitting',
      'thanks for submitting',
      'your application',
      'application received',
      'application has been received',
      'application submitted',
      'application was sent',
      'application status',
      'received your submission',
      'applied to',
      'applied for',
      'applied via linkedin',
      'applied on indeed',
      'indeed apply',
      'your application on handshake',
      'interview request on handshake',
      'applicant',
      'candidate',
      'interview',
      'phone screen',
      'hiring manager',
      'final round',
      'superday',
      'onsite interview',
      'assessment',
      'coding challenge',
      'technical screen',
      'take-home',
      'hackerrank',
      'codility',
      'codesignal',
      'hirevue',
      'coderpad',
      'qualified.io',
      'pymetrics',
      'calendly',
      'goodtime.io',
      'job offer',
      'offer letter',
      'offer of employment',
      'employment agreement',
      'pleased to offer',
      'background check',
      'recruiter',
      'recruiting',
      'recruitment',
      'talent acquisition',
      'hiring team',
      'next steps',
      'unfortunately',
      'we regret to inform',
      'unable to advance',
      'not a match',
      'no longer under consideration',
      'role has been closed',
      'position has been cancelled',
      'filled the position',
      'moving forward',
      'move forward with',
      'not moving forward',
      'decided not to move forward',
      'other candidates',
      'pursuing other candidates',
      'other applicants',
      'not selected',
      'careful consideration',
      'thank you for your interest',
      'greenhouse',
      'greenhouse-mail',
      'lever.co',
      'workday',
      'myworkday',
      'ashby',
      'icims',
      'smartrecruiters',
      'jobvite',
      'taleo',
      'bamboohr',
      'oraclecloud',
      'rippling',
      'gem.com',
      'phenom',
      'avature',
      'dayforce',
    ];

    for (final kw in keywords) {
      if (haystack.contains(kw)) {
        return true;
      }
    }
    return false;
  }

  static String _trimPreservingHeadAndTail(
    String text, {
    required int maxChars,
  }) {
    if (text.length <= maxChars) return text;
    final headLen = (maxChars * 0.70).floor();
    final tailLen = maxChars - headLen - 5;
    if (tailLen <= 100) return text.substring(0, maxChars);
    return '${text.substring(0, headLen)}\n...\n${text.substring(text.length - tailLen)}';
  }

  static String _extractBodyText(Map<String, dynamic> payload) {
    final plainParts = <String>[];
    final htmlParts = <String>[];

    void walk(Map<String, dynamic> part) {
      final mimeType = (part['mimeType'] as String? ?? '').toLowerCase();
      final body = part['body'] as Map<String, dynamic>?;
      final data = body?['data'] as String?;

      if (data != null && data.isNotEmpty) {
        final decoded = _decodeBase64Url(data);
        if (mimeType == 'text/plain') {
          plainParts.add(decoded);
        } else if (mimeType == 'text/html') {
          htmlParts.add(_stripHtml(decoded));
        }
      }

      final parts = part['parts'] as List<dynamic>?;
      if (parts != null) {
        for (final child in parts) {
          if (child is Map<String, dynamic>) {
            walk(child);
          }
        }
      }
    }

    walk(payload);

    final raw = plainParts.isNotEmpty
        ? plainParts.join('\n')
        : htmlParts.join('\n');
    return _normalizeLines(raw);
  }

  static String _decodeBase64Url(String input) {
    try {
      final normalized = base64Url.normalize(input);
      return utf8.decode(base64Url.decode(normalized), allowMalformed: true);
    } catch (_) {
      return '';
    }
  }

  static String _stripHtml(String html) {
    final cleaned = html
        .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), ' ')
        .replaceAll(
          RegExp(r'<head[^>]*>.*?</head>', caseSensitive: false, dotAll: true),
          ' ',
        )
        .replaceAll(
          RegExp(r'<style[^>]*>.*?</style>', caseSensitive: false, dotAll: true),
          ' ',
        )
        .replaceAll(
          RegExp(r'<script[^>]*>.*?</script>', caseSensitive: false, dotAll: true),
          ' ',
        )
        .replaceAll(
          RegExp(r'<br\s*/?>', caseSensitive: false),
          '\n',
        )
        .replaceAll(
          RegExp(r'</(p|div|li|tr|h[1-6]|section|article|blockquote)>',
              caseSensitive: false),
          '\n',
        )
        .replaceAll(RegExp(r'<[^>]+>'), ' ');
    return _unescapeHtml(cleaned);
  }

  static String _normalizeLines(String text) {
    final lines = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t\u00A0]+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .toList();
    return lines.join('\n');
  }

  static String _unescapeHtml(String text) {
    var out = text
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&#160;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&#38;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&ldquo;', '"')
        .replaceAll('&rdquo;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&#39;', "'")
        .replaceAll('&#x27;', "'")
        .replaceAll('&rsquo;', "'")
        .replaceAll('&lsquo;', "'")
        .replaceAll('&ndash;', '-')
        .replaceAll('&mdash;', '—')
        .replaceAll('&bull;', '•');

    out = out.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
      final code = int.tryParse(m.group(1)!);
      if (code == null || code <= 0 || code > 0x10FFFF) return m.group(0)!;
      return String.fromCharCode(code);
    });
    out = out.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
      final code = int.tryParse(m.group(1)!, radix: 16);
      if (code == null || code <= 0 || code > 0x10FFFF) return m.group(0)!;
      return String.fromCharCode(code);
    });
    return out;
  }
}
