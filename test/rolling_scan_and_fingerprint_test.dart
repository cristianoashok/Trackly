import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trackly/models/ai_provider.dart';
import 'package:trackly/models/app_data.dart';
import 'package:trackly/models/email_fingerprint.dart';
import 'package:trackly/models/job_application.dart';
import 'package:trackly/services/ai_classifier_service.dart';
import 'package:trackly/services/gmail_service.dart';
import 'package:trackly/services/job_scanner_service.dart';

String _b64(String text) => base64Url.encode(utf8.encode(text));

void main() {
  group('Rolling scan window & fingerprinting', () {
    test('uses scanStartDate on day 1, then rolling (lastScanDate - 1 day) on days 2, 3, 4', () {
      final startDate = DateTime(2026, 12, 1);
      final day1Data = TracklyCloudData(
        scanStartDate: startDate,
        updatedAt: DateTime(2026, 12, 7),
      );
      expect(day1Data.computeEffectiveQueryStartDate(), DateTime(2026, 12, 1));

      // After Day 1 (Dec 7) finishes, Day 2 scans Dec 6 + Dec 7 (yesterday + today).
      final day2Data = day1Data.copyWith(lastScanDate: DateTime(2026, 12, 7));
      expect(day2Data.computeEffectiveQueryStartDate(), DateTime(2026, 12, 6));

      // After Day 2 (Dec 8) finishes, Day 3 skips Dec 6 and scans Dec 7 + Dec 8.
      final day3Data = day2Data.copyWith(lastScanDate: DateTime(2026, 12, 8));
      expect(day3Data.computeEffectiveQueryStartDate(), DateTime(2026, 12, 7));

      // After Day 3 (Dec 9) finishes, Day 4 skips Dec 6 & Dec 7 and scans Dec 8 + Dec 9.
      final day4Data = day3Data.copyWith(lastScanDate: DateTime(2026, 12, 9));
      expect(day4Data.computeEffectiveQueryStartDate(), DateTime(2026, 12, 8));
    });

    test('skips already-fingerprinted emails and updates existing job on reply', () async {
      var geminiCalls = 0;
      final day1Time = DateTime(2026, 12, 7, 9, 0);
      final day2ReplyTime = DateTime(2026, 12, 8, 10, 30);
      var includeDay2Reply = false;

      final mockClient = MockClient((request) async {
        final url = request.url.toString();

        if (url.contains('/gmail/v1/users/me/messages?')) {
          final messages = [
            if (includeDay2Reply) {'id': 'msg_reply_2', 'threadId': 'thr_1'},
            {'id': 'msg_applied_1', 'threadId': 'thr_1'},
          ];
          return http.Response(jsonEncode({'messages': messages}), 200);
        }

        if (url.endsWith('/gmail/v1/users/me/messages/msg_applied_1?format=full')) {
          return http.Response(
            jsonEncode({
              'id': 'msg_applied_1',
              'threadId': 'thr_1',
              'internalDate': day1Time.millisecondsSinceEpoch.toString(),
              'snippet': 'Thank you for applying to Stripe',
              'payload': {
                'headers': [
                  {'name': 'Subject', 'value': 'Thank you for applying to Stripe'},
                  {'name': 'From', 'value': 'Stripe Recruiting <jobs@stripe.com>'},
                ],
                'mimeType': 'text/plain',
                'body': {
                  'data': _b64(
                    'Hi, thank you for applying for the Operations Analyst role at Stripe.',
                  ),
                },
              },
            }),
            200,
          );
        }

        if (url.endsWith('/gmail/v1/users/me/messages/msg_reply_2?format=full')) {
          return http.Response(
            jsonEncode({
              'id': 'msg_reply_2',
              'threadId': 'thr_1',
              'internalDate': day2ReplyTime.millisecondsSinceEpoch.toString(),
              'snippet': 'We would love to schedule an interview',
              'payload': {
                'headers': [
                  {'name': 'Subject', 'value': 'Re: Thank you for applying to Stripe'},
                  {'name': 'From', 'value': 'Stripe Recruiting <jobs@stripe.com>'},
                ],
                'mimeType': 'text/plain',
                'body': {
                  'data': _b64(
                    'Hi, we reviewed your application and would love to schedule an interview next week.',
                  ),
                },
              },
            }),
            200,
          );
        }

        if (url.contains('generativelanguage.googleapis.com')) {
          expect(url, contains('gemini-3.5-flash-lite:generateContent'));
          expect(url, isNot(contains('key=')));
          expect(request.headers['x-goog-api-key'], 'fake_gemini_key');
          geminiCalls++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final prompt = (((body['contents'] as List).first as Map)['parts']
                  as List)
              .first['text'] as String;

          final isReply = prompt.contains('schedule an interview');
          return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {
                        'text': jsonEncode({
                          'isJobEmail': true,
                          'company': 'Stripe',
                          'role': 'Operations Analyst',
                          'status': isReply ? 'interview' : 'applied',
                          'summary': isReply
                              ? 'Invited to interview next week'
                              : 'Application received by Stripe',
                          'confidence': 0.95,
                        }),
                      }
                    ],
                  },
                }
              ],
            }),
            200,
          );
        }

        return http.Response('Not found: $url', 404);
      });

      final scanner = JobScannerService(
        gmailService: GmailService(client: mockClient),
        aiClassifier: AiClassifierService(client: mockClient),
      );

      // Day 1 scan
      final initialData = TracklyCloudData(
        scanStartDate: DateTime(2026, 12, 1),
        updatedAt: DateTime(2026, 12, 7),
      );

      final day1Result = await scanner.runScan(
        accessToken: 'fake_token',
        currentData: initialData,
        aiProvider: AiProviderType.gemini,
        apiKey: 'fake_gemini_key',
        nowOverride: DateTime(2026, 12, 7, 18, 0),
      );

      expect(day1Result.jobsAdded, 1);
      expect(day1Result.skippedFingerprinted, 0);
      expect(geminiCalls, 1);
      expect(day1Result.updatedData.jobs.single.status, JobStatus.applied);
      expect(
        day1Result.updatedData.fingerprints.containsKey('msg_applied_1'),
        isTrue,
      );

      // Day 2 scan: msg_applied_1 is still in the 2-day window, plus a new reply.
      includeDay2Reply = true;
      final day2Result = await scanner.runScan(
        accessToken: 'fake_token',
        currentData: day1Result.updatedData,
        aiProvider: AiProviderType.gemini,
        apiKey: 'fake_gemini_key',
        nowOverride: DateTime(2026, 12, 8, 18, 0),
      );

      expect(day2Result.skippedFingerprinted, 1);
      expect(day2Result.jobsAdded, 0);
      expect(day2Result.jobsUpdated, 1);
      expect(geminiCalls, 2); // Only the new reply called Gemini!
      expect(day2Result.updatedData.jobs.length, 1);
      expect(day2Result.updatedData.jobs.single.status, JobStatus.interview);
      expect(day2Result.updatedData.jobs.single.timeline.length, 2);
    });

    test('rules-only fallback classifies rejection and test emails accurately', () {
      final testEmail = GmailMessageData(
        id: 'm1',
        threadId: 't1',
        subject: 'Coding Challenge Invitation from Shopify',
        from: 'Shopify Talent <talent@shopify.com>',
        snippet: 'Complete your HackerRank assessment',
        bodyText: 'Please complete the online coding challenge within 72 hours.',
        receivedAt: DateTime(2026, 12, 7),
        internalDateMs: '1',
      );
      final testResult = AiClassifierService.classifyWithRules(testEmail);
      expect(testResult.isJobEmail, isTrue);
      expect(testResult.status, JobStatus.test);

      final rejectEmail = GmailMessageData(
        id: 'm2',
        threadId: 't2',
        subject: 'Update on your application',
        from: 'Careers <careers@acme.com>',
        snippet: 'Unfortunately we will not be moving forward',
        bodyText:
            'Thank you for your time. Unfortunately we have decided to move forward with other candidates.',
        receivedAt: DateTime(2026, 12, 7),
        internalDateMs: '2',
      );
      final rejectResult = AiClassifierService.classifyWithRules(rejectEmail);
      expect(rejectResult.isJobEmail, isTrue);
      expect(rejectResult.status, JobStatus.rejected);

      final alertDigest = GmailMessageData(
        id: 'm3',
        threadId: 't3',
        subject: '12 new jobs matching Software Engineer',
        from: 'LinkedIn Job Alerts <jobalerts-noreply@linkedin.com>',
        snippet: 'Apply now to these jobs you might like',
        bodyText: 'Recommended jobs for you today.',
        receivedAt: DateTime(2026, 12, 7),
        internalDateMs: '3',
      );
      expect(GmailService.looksPotentiallyJobRelated(alertDigest), isFalse);
    });

    test('cloud merge combines jobs and fingerprints without overwriting', () {
      final local = TracklyCloudData(
        scanStartDate: DateTime(2026, 12, 1),
        lastScanDate: DateTime(2026, 12, 7),
        updatedAt: DateTime(2026, 12, 7),
        fingerprints: {
          'm1': EmailFingerprint(
            messageId: 'm1',
            contentHash: 'h1',
            scannedAt: DateTime(2026, 12, 7),
            outcome: FingerprintOutcome.processed,
          ),
        },
      );

      final remote = TracklyCloudData(
        scanStartDate: DateTime(2026, 12, 2),
        lastScanDate: DateTime(2026, 12, 8),
        updatedAt: DateTime(2026, 12, 8),
        fingerprints: {
          'm2': EmailFingerprint(
            messageId: 'm2',
            contentHash: 'h2',
            scannedAt: DateTime(2026, 12, 8),
            outcome: FingerprintOutcome.ignored,
          ),
        },
      );

      final merged = local.mergeWith(remote);
      expect(merged.scanStartDate, DateTime(2026, 12, 1));
      expect(merged.lastScanDate, DateTime(2026, 12, 8));
      expect(merged.fingerprints.keys, containsAll(['m1', 'm2']));
    });

    test('batch Gemini classification parses multiple emails in one API call', () async {
      var apiCalls = 0;
      final mockClient = MockClient((request) async {
        apiCalls++;
        expect(request.headers['x-goog-api-key'], 'fake_key');
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {
                      'text': jsonEncode([
                        {
                          'id': 'e1',
                          'isJobEmail': true,
                          'company': 'ROCKWOOL Group',
                          'role': 'Associate Product Mgmt. Intern',
                          'status': 'applied',
                          'summary': 'Application received',
                          'confidence': 0.95,
                        },
                        {
                          'id': 'e2',
                          'isJobEmail': false,
                          'company': '',
                          'role': '',
                          'status': 'applied',
                          'summary': 'Newsletter',
                          'confidence': 0.9,
                        },
                      ]),
                    }
                  ],
                },
              }
            ],
          }),
          200,
        );
      });

      final classifier = AiClassifierService(client: mockClient);
      final results = await classifier.classifyEmailBatch(
        emails: [
          GmailMessageData(
            id: 'e1',
            threadId: 't1',
            subject: 'Thank you for applying to ROCKWOOL',
            from: 'careers@rockwool.com',
            snippet: 'Application received',
            bodyText: 'Thank you for applying for Associate Product Mgmt. Intern.',
            receivedAt: DateTime(2026, 12, 8),
            internalDateMs: '1',
          ),
          GmailMessageData(
            id: 'e2',
            threadId: 't2',
            subject: 'Weekly newsletter',
            from: 'news@example.com',
            snippet: 'Top stories',
            bodyText: 'Weekly tech stories.',
            receivedAt: DateTime(2026, 12, 8),
            internalDateMs: '2',
          ),
        ],
        provider: AiProviderType.gemini,
        apiKey: 'fake_key',
      );

      expect(apiCalls, 1);
      expect(results['e1']?.isJobEmail, isTrue);
      expect(results['e1']?.company, 'ROCKWOOL Group');
      expect(results['e2']?.isJobEmail, isFalse);
    });
  });
}
