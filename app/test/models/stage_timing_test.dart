import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/app_version.dart';
import 'package:kinhin_app/models/stage_timing.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

final _now = DateTime.utc(2026, 12, 24, 12);

ReferenceDate _ago(int seconds) => ReferenceDate.fromDateTime(_now.subtract(Duration(seconds: seconds)));

(int?, int?, int?) _times(PipelineStepState state, {int? started, int? finished, int? typical}) {
  final timing = StageTiming(
    state: state,
    now: _now,
    startedAt: started == null ? null : _ago(started),
    finishedAt: finished == null ? null : _ago(finished),
    typical: typical == null ? null : Duration(seconds: typical),
  );
  return (timing.elapsed?.inSeconds, timing.sinceFinish?.inSeconds, timing.left?.inSeconds);
}

void main() {
  test('what runs counts up, and down from its typical time', () {
    expect(_times(PipelineStepState.running, started: 30), (30, null, null));
    expect(_times(PipelineStepState.running, started: 30, typical: 48), (30, null, 18));
    expect(_times(PipelineStepState.running, started: 60, typical: 48), (60, null, null));
    expect(_times(PipelineStepState.running, typical: 48), (null, null, 48));
  });

  test('what waits needs all of its typical time', () {
    expect(_times(PipelineStepState.pending, typical: 36), (null, null, 36));
    expect(_times(PipelineStepState.pending), (null, null, null));
  });

  test('what has ended keeps its duration', () {
    expect(_times(PipelineStepState.succeeded, started: 100, finished: 40, typical: 90), (60, 40, null));
    expect(_times(PipelineStepState.failed, started: 100), (null, null, null));
  });

  test('a clock that is a little behind gives no negative time', () {
    expect(_times(PipelineStepState.running, started: -5), (0, null, null));
  });

  test('a build without a version belongs to every daemon', () {
    expect(const AppVersion('').differsFrom('1.8.0'), isFalse);
    expect(const AppVersion('1.8.0').differsFrom('1.8.0'), isFalse);
    expect(const AppVersion('1.9.0').differsFrom('1.8.0'), isTrue);
  });
}
