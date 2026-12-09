import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trackly/models/ai_provider.dart';
import 'package:trackly/models/app_data.dart';
import 'package:trackly/models/email_fingerprint.dart';
import 'package:trackly/models/job_application.dart';
import 'package:trackly/services/ai_classifier_service.dart';
import 'package:trackly/services/background_sync_service.dart';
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

    test('polite rejection starting with thank you for applying upgrades Applied job to Rejected', () async {
      final appliedTime = DateTime(2026, 11, 5, 6, 49);
      final rejectedTime = DateTime(2026, 11, 20, 14, 0);

      final blackrockReject = GmailMessageData(
        id: 'br_reject',
        threadId: 'thr_different',
        subject: 'Your application to BlackRock',
        from: 'BlackRock Talent <careers@blackrock.com>',
        snippet: 'Thank you for taking the time to apply',
        bodyText:
            'Hi Ashok, Thank you for taking the time to apply to the position at BlackRock. '
            'After careful consideration, we have decided to move forward with other candidates at this time.',
        receivedAt: rejectedTime,
        internalDateMs: rejectedTime.millisecondsSinceEpoch.toString(),
      );

      expect(GmailService.looksPotentiallyJobRelated(blackrockReject), isTrue);
      final ruleResult = AiClassifierService.classifyWithRules(blackrockReject);
      expect(ruleResult.isJobEmail, isTrue);
      expect(ruleResult.status, JobStatus.rejected);
      expect(ruleResult.company, contains('BlackRock'));

      final mockClient = MockClient((request) async {
        final url = request.url.toString();
        if (url.contains('/gmail/v1/users/me/messages?')) {
          return http.Response(
            jsonEncode({
              'messages': [
                {'id': 'br_reject', 'threadId': 'thr_different'},
              ],
            }),
            200,
          );
        }
        if (url.endsWith('/gmail/v1/users/me/messages/br_reject?format=full')) {
          return http.Response(
            jsonEncode({
              'id': 'br_reject',
              'threadId': 'thr_different',
              'internalDate': rejectedTime.millisecondsSinceEpoch.toString(),
              'snippet': blackrockReject.snippet,
              'payload': {
                'headers': [
                  {'name': 'Subject', 'value': blackrockReject.subject},
                  {'name': 'From', 'value': blackrockReject.from},
                ],
                'mimeType': 'text/plain',
                'body': {'data': _b64(blackrockReject.bodyText)},
              },
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final scanner = JobScannerService(
        gmailService: GmailService(
          client: mockClient,
          initialRetryDelay: Duration.zero,
        ),
        aiClassifier: AiClassifierService(client: mockClient),
        batchPause: Duration.zero,
      );

      final existingData = TracklyCloudData(
        scanStartDate: DateTime(2026, 11, 1),
        updatedAt: appliedTime,
        jobs: [
          JobApplication(
            id: 'job_br_1',
            company: 'BlackRock',
            role: 'Associate, Product Manager',
            status: JobStatus.applied,
            appliedDate: appliedTime,
            lastUpdated: appliedTime,
            latestNote: 'Application received',
            sourceThreadId: 'thr_applied',
          ),
        ],
      );

      final res = await scanner.runScan(
        accessToken: 'tok',
        currentData: existingData,
        aiProvider: AiProviderType.rulesOnly,
        apiKey: '',
        nowOverride: DateTime(2026, 12, 8),
      );

      expect(res.jobsUpdated, 1);
      expect(res.updatedData.jobs.single.status, JobStatus.rejected);
      expect(res.updatedData.jobs.single.role, 'Associate, Product Manager');
      expect(
        res.updatedData.jobs.single.timeline.last.evidenceQuote,
        contains('move forward with other candidates'),
      );
    });

    test('GmailService retries transient 403 rateLimitExceeded and recovers cleanly', () async {
      var attempts = 0;
      final mockClient = MockClient((request) async {
        attempts++;
        if (attempts <= 2) {
          return http.Response(
            jsonEncode({
              'error': {
                'code': 403,
                'message': 'Quota exceeded for quota metric Total Query Cost',
                'errors': [
                  {'reason': 'rateLimitExceeded'}
                ],
              },
            }),
            403,
          );
        }
        return http.Response(
          jsonEncode({
            'id': 'm_rate',
            'threadId': 'thr_r',
            'internalDate': DateTime(2026, 12, 8).millisecondsSinceEpoch.toString(),
            'snippet': 'Application update',
            'payload': {
              'headers': [
                {'name': 'Subject', 'value': 'BlackRock update'},
                {'name': 'From', 'value': 'BlackRock <jobs@blackrock.com>'},
              ],
              'mimeType': 'text/plain',
              'body': {'data': _b64('Hello')},
            },
          }),
          200,
        );
      });

      final gmail = GmailService(
        client: mockClient,
        initialRetryDelay: Duration.zero,
      );
      final msg = await gmail.fetchMessage(
        accessToken: 'tok',
        messageId: 'm_rate',
      );

      expect(attempts, 3);
      expect(msg.subject, 'BlackRock update');

      // Also verify exhaustion throws GmailRateLimitException specifically.
      final alwaysLimitedClient = MockClient((_) async => http.Response(
            '{"error":{"errors":[{"reason":"rateLimitExceeded"}]}}',
            403,
          ));
      final failingGmail = GmailService(
        client: alwaysLimitedClient,
        initialRetryDelay: Duration.zero,
      );
      await expectLater(
        failingGmail.fetchMessage(accessToken: 'tok', messageId: 'm_fail'),
        throwsA(isA<GmailRateLimitException>()),
      );
    });

    test('JobScannerService stops cleanly on cancellation and preserves partial progress', () async {
      var cancelled = false;
      final mockClient = MockClient((request) async {
        final url = request.url.toString();
        if (url.contains('/gmail/v1/users/me/messages?')) {
          return http.Response(
            jsonEncode({
              'messages': [
                {'id': 'm_4', 'threadId': 't4'},
                {'id': 'm_3', 'threadId': 't3'},
                {'id': 'm_2', 'threadId': 't2'},
                {'id': 'm_1', 'threadId': 't1'},
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'id': url.split('/messages/').last.split('?').first,
            'threadId': 'thr',
            'internalDate': DateTime(2026, 12, 8).millisecondsSinceEpoch.toString(),
            'snippet': 'Thank you for applying to Stripe',
            'payload': {
              'headers': [
                {'name': 'Subject', 'value': 'Thank you for applying to Stripe'},
                {'name': 'From', 'value': 'Stripe <jobs@stripe.com>'},
              ],
              'mimeType': 'text/plain',
              'body': {'data': _b64('Thank you for applying at Stripe.')},
            },
          }),
          200,
        );
      });

      final scanner = JobScannerService(
        gmailService: GmailService(
          client: mockClient,
          initialRetryDelay: Duration.zero,
        ),
        aiClassifier: AiClassifierService(client: mockClient),
        batchPause: Duration.zero,
      );

      TracklyCloudData? savedCheckpoint;
      await expectLater(
        scanner.runScan(
          accessToken: 'tok',
          currentData: TracklyCloudData(
            scanStartDate: DateTime(2026, 12, 1),
            updatedAt: DateTime(2026, 12, 8),
          ),
          aiProvider: AiProviderType.rulesOnly,
          apiKey: '',
          nowOverride: DateTime(2026, 12, 8),
          isCancelled: () => cancelled,
          onCheckpoint: (partial) async {
            savedCheckpoint = partial;
            cancelled = true;
          },
        ),
        throwsA(
          isA<ScanInterruptedException>().having(
            (e) => e.cause,
            'cause',
            isA<ScanCancelledException>(),
          ),
        ),
      );

      expect(savedCheckpoint, isNotNull);
      expect(savedCheckpoint!.fingerprints.length, 3);
      expect(savedCheckpoint!.jobs, isNotEmpty);
    });

    test('enrichWithEmailDetails extracts deadline, meeting link, recruiter, and portal URL', () {
      final received = DateTime(2026, 12, 8, 10, 0);
      final email = GmailMessageData(
        id: 'm_details',
        threadId: 't_details',
        subject: 'Shopify Assessment & Recruiter Intro',
        from: 'Sarah Chen <sarah.chen@shopify.com>',
        snippet: 'Complete HackerRank within 72 hours',
        bodyText:
            'Hi there, please complete your HackerRank test within 72 hours at '
            'https://www.hackerrank.com/test/abc123 and track status on '
            'https://boards.greenhouse.io/shopify/jobs/12345.',
        receivedAt: received,
        internalDateMs: received.millisecondsSinceEpoch.toString(),
      );

      final enriched = AiClassifierService.enrichWithEmailDetails(
        const AiEmailClassification(
          isJobEmail: true,
          company: 'Shopify',
          role: 'Support Analyst',
          status: JobStatus.test,
          summary: 'Assessment invitation received',
          confidence: 0.9,
        ),
        email,
      );

      expect(enriched.meetingUrl, 'https://www.hackerrank.com/test/abc123');
      expect(enriched.portalUrl, 'https://boards.greenhouse.io/shopify/jobs/12345');
      expect(enriched.recruiterName, 'Sarah Chen');
      expect(enriched.recruiterEmail, 'sarah.chen@shopify.com');
      expect(enriched.nextDeadline, received.add(const Duration(hours: 72)));
      expect(enriched.deadlineLabel, 'Assessment due');
    });

    test('BackgroundSyncService filters Interview, Test, Offer, and Priority Rejected alerts', () {
      final now = DateTime(2026, 12, 8);
      final oldJobs = [
        JobApplication(
          id: 'j_applied',
          company: 'Acme',
          role: 'PM',
          status: JobStatus.applied,
          appliedDate: now,
          lastUpdated: now,
          latestNote: 'Applied',
        ),
        JobApplication(
          id: 'j_prio',
          company: 'BlackRock',
          role: 'Associate',
          status: JobStatus.applied,
          appliedDate: now,
          lastUpdated: now,
          latestNote: 'Applied',
          isPriority: true,
        ),
      ];
      final newJobs = [
        oldJobs[0].copyWith(status: JobStatus.rejected), // non-priority rejection -> ignored
        oldJobs[1].copyWith(status: JobStatus.rejected), // priority rejection -> alert!
        JobApplication(
          id: 'j_new_int',
          company: 'Stripe',
          role: 'Ops',
          status: JobStatus.interview,
          appliedDate: now,
          lastUpdated: now,
          latestNote: 'Interview call',
        ),
      ];

      final notable = BackgroundSyncService.filterNotifiableUpdates(
        previousJobs: oldJobs,
        nextJobs: newJobs,
      );
      expect(notable.map((j) => j.id), containsAll(['j_prio', 'j_new_int']));
      expect(notable.map((j) => j.id), isNot(contains('j_applied')));
    });

    test('ChatGPT, Claude, and Copilot (GitHub Models & Azure) classify emails cleanly', () async {
      final sampleEmail = GmailMessageData(
        id: 'm_multi',
        threadId: 't_multi',
        subject: 'Interview invitation from Figma for Product Designer',
        from: 'Alex Rivera <alex@figma.com>',
        snippet: 'Schedule your interview',
        bodyText: 'Hi, we would love to schedule an interview via https://zoom.us/j/998877.',
        receivedAt: DateTime(2026, 12, 9, 10, 0),
        internalDateMs: '1',
      );

      final openAiModelsAttempted = <String>[];
      final mockClient = MockClient((request) async {
        final url = request.url.toString();
        if (url == 'https://api.openai.com/v1/chat/completions') {
          expect(request.headers['Authorization'], 'Bearer sk-openai-test');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final model = body['model'] as String;
          openAiModelsAttempted.add(model);
          if (model == 'gpt-4.1-mini') {
            return http.Response('{"error":{"code":"model_not_found"}}', 404);
          }
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({
                      'isJobEmail': true,
                      'company': 'Figma',
                      'role': 'Product Designer',
                      'status': 'interview',
                      'summary': 'Invited to Figma design interview',
                      'confidence': 0.94,
                    }),
                  },
                }
              ],
            }),
            200,
          );
        }

        if (url == 'https://api.anthropic.com/v1/messages') {
          expect(request.headers['x-api-key'], 'sk-ant-test');
          expect(request.headers['anthropic-version'], '2023-06-01');
          return http.Response(
            jsonEncode({
              'content': [
                {
                  'type': 'text',
                  'text': '```json\n${jsonEncode({
                    'isJobEmail': true,
                    'company': 'Figma',
                    'role': 'Product Designer',
                    'status': 'interview',
                    'summary': 'Interview invite from Figma',
                    'confidence': 0.95,
                  })}\n```',
                }
              ],
            }),
            200,
          );
        }

        if (url == 'https://models.github.ai/inference/chat/completions') {
          expect(request.headers['Authorization'], 'Bearer github_pat_test');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['model'], 'openai/gpt-4.1-mini');
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({
                      'items': [
                        {
                          'id': 'm_multi',
                          'isJobEmail': true,
                          'company': 'Figma',
                          'role': 'Product Designer',
                          'status': 'interview',
                          'summary': 'Scheduled interview call',
                          'confidence': 0.91,
                        },
                      ],
                    }),
                  },
                }
              ],
            }),
            200,
          );
        }

        if (url.contains('mycorp.openai.azure.com')) {
          expect(request.headers['api-key'], 'azure-key-123');
          expect(request.headers.containsKey('Authorization'), isFalse);
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({
                      'isJobEmail': true,
                      'company': 'Figma',
                      'role': 'Product Designer',
                      'status': 'interview',
                      'summary': 'Azure Copilot interview result',
                      'confidence': 0.9,
                    }),
                  },
                }
              ],
            }),
            200,
          );
        }

        return http.Response('Unexpected $url', 404);
      });

      final classifier = AiClassifierService(
        client: mockClient,
        initialRetryDelay: Duration.zero,
      );

      final chatGptRes = await classifier.classifyEmail(
        email: sampleEmail,
        provider: AiProviderType.chatgpt,
        apiKey: 'sk-openai-test',
      );
      expect(openAiModelsAttempted, ['gpt-4.1-mini', 'gpt-4o-mini']);
      expect(chatGptRes.status, JobStatus.interview);
      expect(chatGptRes.meetingUrl, 'https://zoom.us/j/998877');

      final claudeRes = await classifier.classifyEmail(
        email: sampleEmail,
        provider: AiProviderType.claude,
        apiKey: 'sk-ant-test',
      );
      expect(claudeRes.company, 'Figma');
      expect(claudeRes.status, JobStatus.interview);

      final ghBatch = await classifier.classifyEmailBatch(
        emails: [
          sampleEmail,
          GmailMessageData(
            id: 'm_2',
            threadId: 't_2',
            subject: 'Newsletter',
            from: 'news@example.com',
            snippet: 'Digest',
            bodyText: 'News',
            receivedAt: DateTime(2026, 12, 9),
            internalDateMs: '2',
          ),
        ],
        provider: AiProviderType.copilot,
        apiKey: 'github_pat_test',
      );
      expect(ghBatch['m_multi']?.status, JobStatus.interview);

      final azureRes = await classifier.classifyEmail(
        email: sampleEmail,
        provider: AiProviderType.copilot,
        apiKey: 'azure-key-123',
        copilotEndpoint:
            'https://mycorp.openai.azure.com/openai/deployments/gpt4/chat/completions?api-version=2024-08-01-preview',
      );
      expect(azureRes.summary, 'Azure Copilot interview result');
    });

    test('Accuracy review: separates distinct roles at same company, blocks status regression, and filters outgoing/survey noise', () async {
      // 1. Outgoing SENT-only message & candidate experience surveys are ignored.
      final sentFollowUp = GmailMessageData(
        id: 'm_sent',
        threadId: 'thr_1',
        subject: 'Thank you for interviewing me today',
        from: 'Ashok <ashok@gmail.com>',
        snippet: 'Thank you for interviewing me',
        bodyText: 'Thank you for the interview today!',
        receivedAt: DateTime(2026, 12, 9),
        internalDateMs: '1',
        isSentOnly: true,
      );
      expect(GmailService.looksPotentiallyJobRelated(sentFollowUp), isFalse);

      final surveyEmail = GmailMessageData(
        id: 'm_survey',
        threadId: 'thr_survey',
        subject: 'How was your application experience at BlackRock?',
        from: 'BlackRock <careers@blackrock.com>',
        snippet: 'Share feedback',
        bodyText: 'Please complete this quick candidate experience survey.',
        receivedAt: DateTime(2026, 12, 9),
        internalDateMs: '2',
      );
      expect(GmailService.looksPotentiallyJobRelated(surveyEmail), isFalse);

      // 2. HTML <br>/entities decode preserving head & tail without truncating footer text.
      final longPaddedAppliedHtml =
          '<p>Welcome to BlackRock Recruiting</p>'
          '${'Header spacer information. ' * 160}'
          '<p>Application received &amp; currently under review for Product Manager.</p>';
      final mockClient = MockClient((request) async {
        final url = request.url.toString();
        if (url.contains('/gmail/v1/users/me/messages?')) {
          return http.Response(
            jsonEncode({
              'messages': [
                {'id': 'msg_late_applied', 'threadId': 'thr_pm'},
                {'id': 'msg_second_role', 'threadId': 'thr_swe'},
              ],
            }),
            200,
          );
        }
        if (url.endsWith('/gmail/v1/users/me/messages/msg_late_applied?format=full')) {
          return http.Response(
            jsonEncode({
              'id': 'msg_late_applied',
              'threadId': 'thr_pm',
              'labelIds': ['INBOX'],
              'internalDate': DateTime(2026, 12, 9).millisecondsSinceEpoch.toString(),
              'snippet': 'Thank you for applying',
              'payload': {
                'headers': [
                  {'name': 'Subject', 'value': 'Thank you for applying for Product Manager at BlackRock'},
                  {'name': 'From', 'value': 'BlackRock Recruiting <jobs@blackrock.com>'},
                ],
                'mimeType': 'text/html',
                'body': {'data': _b64(longPaddedAppliedHtml)},
              },
            }),
            200,
          );
        }
        if (url.endsWith('/gmail/v1/users/me/messages/msg_second_role?format=full')) {
          return http.Response(
            jsonEncode({
              'id': 'msg_second_role',
              'threadId': 'thr_swe',
              'labelIds': ['INBOX'],
              'internalDate': DateTime(2026, 12, 8).millisecondsSinceEpoch.toString(),
              'snippet': 'Application received for Software Engineer Intern',
              'payload': {
                'headers': [
                  {'name': 'Subject', 'value': 'Thank you for applying for Software Engineer Intern'},
                  {'name': 'From', 'value': 'BlackRock Recruiting <jobs@blackrock.com>'},
                ],
                'mimeType': 'text/plain',
                'body': {
                  'data': _b64('Thank you for applying for Software Engineer Intern at BlackRock.'),
                },
              },
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final gmail = GmailService(client: mockClient, initialRetryDelay: Duration.zero);
      final fetched = await gmail.fetchMessage(accessToken: 'tok', messageId: 'msg_late_applied');
      expect(fetched.bodyText, contains('Application received & currently under review'));

      // 3. Separate distinct roles at same company & do NOT demote existing Interview back to Applied.
      final existingPmInterview = JobApplication(
        id: 'job_br_pm',
        company: 'BlackRock Inc.',
        role: 'Product Manager',
        status: JobStatus.interview,
        appliedDate: DateTime(2026, 12, 1),
        lastUpdated: DateTime(2026, 12, 5),
        latestNote: 'Invited to interview',
        sourceThreadId: 'thr_pm',
      );
      final scanner = JobScannerService(
        gmailService: gmail,
        aiClassifier: AiClassifierService(client: mockClient),
        batchPause: Duration.zero,
      );
      final scanRes = await scanner.runScan(
        accessToken: 'tok',
        currentData: TracklyCloudData(
          scanStartDate: DateTime(2026, 12, 1),
          updatedAt: DateTime(2026, 12, 5),
          jobs: [existingPmInterview],
        ),
        aiProvider: AiProviderType.rulesOnly,
        apiKey: '',
        nowOverride: DateTime(2026, 12, 9),
      );

      expect(scanRes.updatedData.jobs.length, 2);
      final pmCard = scanRes.updatedData.jobs.firstWhere((j) => j.id == 'job_br_pm');
      final sweCard = scanRes.updatedData.jobs.firstWhere((j) => j.id != 'job_br_pm');
      expect(pmCard.status, JobStatus.interview); // Must NOT regress to Applied!
      expect(sweCard.role, 'Software Engineer Intern');
      expect(sweCard.status, JobStatus.applied);
    });
  });
}
