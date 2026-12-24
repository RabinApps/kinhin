import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/ui/components/app_banner.dart';
import 'package:kinhin_app/ui/components/app_row.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/selectable.dart';
import 'package:kinhin_app/ui/theme/width_class.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';

void main() {
  /// Selects [text] with the mouse, from its first letter to its last.
  Future<void> select(WidgetTester tester, String text) async {
    final box = tester.getRect(find.text(text));
    final mouse = await tester.startGesture(box.topLeft + const Offset(1, 5), kind: PointerDeviceKind.mouse);
    await tester.pump(kDoubleTapTimeout);
    await mouse.moveTo(box.bottomRight - const Offset(1, 5));
    await tester.pump();
    await mouse.up();
    await tester.pumpAndSettle();
  }

  /// What the clipboard gets from the copy shortcut.
  Future<String?> copy(WidgetTester tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    return copied;
  }

  testWidgets('a banner, a note and the lines of a row can be selected and copied', (tester) async {
    await showWidget(
      tester,
      const Column(
        children: [
          AppBanner('disk is full', widthClass: WidthClass.regular, color: Colors.red),
          Note('exit code 3'),
          AppRow(title: 'Webhook', lines: ['https://example.com'], value: 'on', error: 'refused'),
        ],
      ),
    );
    for (final text in ['disk is full', 'exit code 3', 'https://example.com', 'on', 'refused']) {
      await select(tester, text);
      expect(await copy(tester), text);
    }
  });

  testWidgets('a row that opens something keeps its click, and so do the buttons in a row', (tester) async {
    final pressed = <String>[];
    await showWidget(
      tester,
      Column(
        children: [
          AppRow(title: 'vm-a1', lines: const ['acme/web'], onTap: () => pressed.add('row')),
          AppRow(
            title: 'vm-a2',
            buttons: [AppButton('Delete', onPressed: () => pressed.add('button'))],
          ),
        ],
      ),
    );
    for (final text in ['acme/web', 'Delete']) {
      await tester.tap(find.text(text), kind: PointerDeviceKind.mouse);
    }
    expect(pressed, ['row', 'button']);
  });

  testWidgets('to a screen reader and the Tab key it is plain text', (tester) async {
    final semantics = tester.ensureSemantics();
    await showWidget(
      tester,
      Column(
        children: [
          const Note('exit code 3'),
          AppButton('Next', onPressed: () {}),
        ],
      ),
    );
    expect(
      find.semantics.byLabel('exit code 3').evaluate().single,
      isSemantics(label: 'exit code 3', isTextField: false, isFocusable: false),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(Focus.of(tester.element(find.text('Next'))).hasPrimaryFocus, isTrue);
    semantics.dispose();
  });

  testWidgets('a badge stays out of the selection around it', (tester) async {
    await showWidget(
      tester,
      const Selectable(
        child: Row(
          children: [
            Text('one'),
            NotSelectable(child: Text('two')),
          ],
        ),
      ),
    );
    await select(tester, 'one');
    expect(await copy(tester), 'one');
  });
}
