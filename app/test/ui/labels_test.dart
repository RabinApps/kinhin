import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/schema/accounts.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';

/// What a screen reader says for each button on screen, and twice what it says for two of them.
List<String> _repeated(WidgetTester tester) {
  final heard = <String>{};
  return [
    for (final button in tester.widgetList<AppButton>(find.byType(AppButton)))
      if (!heard.add(button.semanticLabel ?? button.label)) button.semanticLabel ?? button.label,
  ];
}

void main() {
  for (final (what, fleet) in [('a busy machine', DemoFleet.running), ('a new machine', DemoFleet.setup)]) {
    testWidgets('no two buttons of a page sound the same, on $what', (tester) async {
      await openApp(tester, FakeKinhinClient(fleet), size: const Size(1300, 6000));
      for (final section in Section.values) {
        await goTo(tester, section);
        expect(_repeated(tester), isEmpty, reason: '$section');
      }
      for (final pane in DiagnosticsPane.values) {
        shellOf(tester).showDiagnostics(pane);
        await tester.pumpAndSettle();
        expect(_repeated(tester), isEmpty, reason: '$pane');
      }
    });
  }

  testWidgets('no two buttons of the setup sound the same', (tester) async {
    final client = FakeKinhinClient(DemoFleet.setup);
    for (final runtime in const [RuntimeId.tart, RuntimeId.appleContainer, RuntimeId.docker]) {
      client.accounts.tools[runtime] = ToolState.missing;
    }
    await openApp(tester, client, size: const Size(1300, 4000));
    expect(_repeated(tester), isEmpty);
    await tester.tap(find.widgetWithText(AppButton, 'Skip for now'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppButton, 'Install & use it'), findsAtLeast(2));
    expect(_repeated(tester), isEmpty);
  });
}
