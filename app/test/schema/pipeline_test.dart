import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/schema/pipeline.dart';
import 'package:kinhin_app/schema/queue_eta.dart';

void main() {
  test('reads the typical times', () async {
    final detail = (await FakeKinhinClient(DemoFleet.running).pipelines.pipeline('vm-a1'))!.detail;
    Object? onTheWire(Object? value) => jsonDecode(jsonEncode(value));
    final json = detail.toJson();
    expect(Pipeline.fromJson(onTheWire(json)).typical, isEmpty);
    final jobs = [
      for (final job in detail.jobs)
        {
          ...job.toJson(),
          if (job.id == '1') 'estimatedDurationSeconds': 178,
          'steps': [
            for (final step in job.steps) {...step.toJson(), if (step.name == 'Test') 'estimatedDurationSeconds': 36.5},
          ],
        },
    ];
    final pipeline = Pipeline.fromJson(onTheWire({...json, 'jobs': jobs}));
    expect(pipeline.detail.jobs.map((job) => job.id), detail.jobs.map((job) => job.id));
    expect(pipeline.typical, {
      (job: '1', step: null): const Duration(seconds: 178),
      (job: '1', step: 3): const Duration(milliseconds: 36500),
    });
  });

  test('what is not a pipeline is an error', () {
    expect(() => Pipeline.fromJson('no'), throwsFormatException);
  });

  test('an estimate needs its samples', () {
    EtaState state(int samples, {bool enabled = true}) =>
        QueueEta(enabled: enabled, samples: samples, minSamples: 5).state;
    expect([state(9, enabled: false), state(0), state(4), state(5)], EtaState.values);
  });
}
