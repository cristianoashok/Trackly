import 'package:flutter_test/flutter_test.dart';
import 'package:trackly/models/job_application.dart';

JobTimelineEvent _email(JobStatus s, DateTime d, String id) =>
    JobTimelineEvent(status: s, date: d, note: 'email $id', emailId: id);

void main() {
  final t0 = DateTime(2026, 12, 1);
  final base = JobApplication(
    id: '1',
    company: 'QuikrSignal',
    role: 'PM',
    status: JobStatus.test,
    appliedDate: t0,
    lastUpdated: t0,
    latestNote: '',
    timeline: [_email(JobStatus.test, t0, 'e1')],
  );
  final mark = JobTimelineEvent(
    status: JobStatus.test,
    date: DateTime(2026, 12, 2),
    note: 'Assessment 1 taken',
    emailId: 'done:1',
    done: true,
  );

  test('a new assessment is round 1 and not waiting', () {
    expect(base.isWaitingForResult, isFalse);
    expect(base.currentRound, 1);
    expect(base.stageName, 'Assessment');
  });

  test('marking it taken waits for the result and survives JSON', () {
    final taken = base.copyWith(timeline: [...base.timeline, mark]);
    expect(taken.isWaitingForResult, isTrue);
    expect(taken.currentRound, 1);
    expect(JobApplication.fromJson(taken.toJson()).isWaitingForResult, isTrue);
  });

  test('a later email makes it active again as Assessment 2', () {
    final next = base.copyWith(timeline: [
      ...base.timeline,
      mark,
      _email(JobStatus.test, DateTime(2026, 12, 5), 'e2'),
    ]);
    expect(next.isWaitingForResult, isFalse);
    expect(next.currentRound, 2);
  });

  test('an older email does not undo the mark', () {
    final reminder = base.copyWith(timeline: [
      ...base.timeline,
      _email(JobStatus.test, DateTime(2026, 12, 1, 12), 'reminder'),
      mark,
    ]);
    expect(reminder.isWaitingForResult, isTrue);
  });

  test('moving to interview starts Interview 1', () {
    final interview = base.copyWith(status: JobStatus.interview, timeline: [
      ...base.timeline,
      mark,
      _email(JobStatus.interview, DateTime(2026, 12, 6), 'e3'),
    ]);
    expect(interview.isWaitingForResult, isFalse);
    expect(interview.currentRound, 1);
    expect(interview.stageName, 'Interview');
  });

  test('undo survives merging with a copy that still has the mark', () {
    final taken = base.copyWith(timeline: [...base.timeline, mark]);
    final undone = taken.copyWith(timeline: [
      ...taken.timeline,
      JobTimelineEvent(
        status: JobStatus.test,
        date: DateTime(2026, 12, 3),
        note: 'Undid',
        emailId: 'undo:done:1',
      ),
    ]);
    expect(undone.isWaitingForResult, isFalse);
    expect(undone.mergeWith(taken).isWaitingForResult, isFalse);
    expect(taken.mergeWith(undone).isWaitingForResult, isFalse);
    expect(undone.visibleTimeline, hasLength(1));
  });
}
