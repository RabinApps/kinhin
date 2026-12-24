import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/app.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/desktop/system_services.dart';
import 'package:kinhin_app/main.dart' as program;
import 'package:kinhin_app/rpc/support_directory.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('a demo needs its name and a debug build', () {
    Object client(String? demo, {bool allowDemo = true}) => chooseClient(
      os: HostOs.linux,
      environment: {'HOME': '/home/a', 'KINHIN_DEMO': ?demo},
      workingDirectory: '/',
      allowDemo: allowDemo,
    );
    expect(client('running'), isA<FakeKinhinClient>());
    expect(client('running', allowDemo: false), isA<RpcKinhinClient>());
    expect(client('nonsense'), isA<RpcKinhinClient>());
    expect(client(null), isA<RpcKinhinClient>());
  });

  testWidgets('the program opens the window', (tester) async {
    await tester.runAsync(() async {
      program.main(makeServices: SystemServices.new);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    // Which page it opens on is this machine's saved choice.
    expect(find.byType(AppShell), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
