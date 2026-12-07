import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Outcome recorded when an email is scanned and fingerprinted.
enum FingerprintOutcome {
  processed,
  ignored;

  static FingerprintOutcome fromString(String? raw) {
    if (raw == 'processed') return FingerprintOutcome.processed;
    return FingerprintOutcome.ignored;
  }
}

/// Unique fingerprint for a scanned Gmail message so Trackly never
/// re-scans or wastes AI calls on the same email across rolling windows
/// or across Windows/Android devices.
class EmailFingerprint {
  final String messageId;
  final String contentHash;
  final DateTime scannedAt;
  final FingerprintOutcome outcome;
  final String? matchedJobId;

  const EmailFingerprint({
    required this.messageId,
    required this.contentHash,
    required this.scannedAt,
    required this.outcome,
    this.matchedJobId,
  });

  /// Deterministic SHA-256 fingerprint from Gmail message ID, subject, and internal timestamp.
  static String computeHash({
    required String messageId,
    required String subject,
    required String internalDateMs,
  }) {
    final payload = '$messageId|$subject|$internalDateMs';
    return sha256.convert(utf8.encode(payload)).toString().substring(0, 16);
  }

  Map<String, dynamic> toJson() => {
        'messageId': messageId,
        'contentHash': contentHash,
        'scannedAt': scannedAt.toUtc().toIso8601String(),
        'outcome': outcome.name,
        if (matchedJobId != null) 'matchedJobId': matchedJobId,
      };

  factory EmailFingerprint.fromJson(Map<String, dynamic> json) {
    return EmailFingerprint(
      messageId: json['messageId'] as String? ?? '',
      contentHash: json['contentHash'] as String? ?? '',
      scannedAt:
          DateTime.tryParse(json['scannedAt'] as String? ?? '')?.toLocal() ??
              DateTime.now(),
      outcome: FingerprintOutcome.fromString(json['outcome'] as String?),
      matchedJobId: json['matchedJobId'] as String?,
    );
  }
}
