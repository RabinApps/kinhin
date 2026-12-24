import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/container_listing.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  test('refuses what does not exist, like the daemon', () {
    final client = FakeKinhinClient(DemoFleet.running).diagnostics;
    final refused = throwsA(isA<DaemonRefused>());
    expect(client.approveHealing('h-9'), refused);
    expect(client.cancelBenchmark('bench-9'), refused);
    expect(client.changeContainer(RuntimeId.docker, 'd9', ContainerAction.start), refused);
  });
}
