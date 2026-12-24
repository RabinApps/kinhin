import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/fields.dart';
import 'package:material_ui/material_ui.dart';

/// The text field that a screen reader calls [name].
Finder fieldNamed(String name) => find.descendant(
  of: find.byWidgetPredicate((it) => it is AppTextField && (it.semanticLabel ?? it.label) == name),
  matching: find.byType(TextField),
);

/// The buttons called [label].
Finder buttonNamed(String label) => find.widgetWithText(AppButton, label);

/// Whether the first button called [label] can be pressed.
bool canPress(WidgetTester tester, String label) =>
    tester.widget<AppButton>(buttonNamed(label).first).onPressed != null;

/// Scrolls to [target], presses it, and waits until the app is still.
Future<void> press(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Like [press], while the daemon refuses the next call.
Future<void> pressRefused(WidgetTester tester, FakeKinhinClient client, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  client.connection.failOnce = const DaemonRefused('busy');
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Scrolls to the field called [name] and types [text] in place of what it holds.
Future<void> typeInto(WidgetTester tester, String name, String text) async {
  // In the middle, so that typing does not scroll, which would close a list.
  await Scrollable.ensureVisible(tester.element(fieldNamed(name)), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.enterText(fieldNamed(name), text);
  await tester.pumpAndSettle();
}
