import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/ui/components/app_dialog.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/default_button.dart';
import 'package:kinhin_app/ui/components/fields.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';

/// The systems the app runs on. Each has its own shortcuts in text fields.
const _systems = TargetPlatformVariant({TargetPlatform.macOS, TargetPlatform.linux, TargetPlatform.windows});

void main() {
  /// Opens a sheet over a page whose own default button adds "page". Its Save adds "save" and closes it.
  Future<List<String>> openSheet(
    WidgetTester tester, {
    List<Widget> body = const [],
    bool canSave = true,
    List<Widget> Function(VoidCallback save)? actions,
  }) async {
    final pressed = <String>[];
    await showWidget(
      tester,
      Builder(
        builder: (page) => Column(
          children: [
            DefaultButton(AppButton('Apply', onPressed: () => pressed.add('page'))),
            AppButton(
              'Open',
              onPressed: () => showSheet<void>(page, (context) {
                void save() {
                  pressed.add('save');
                  Navigator.pop(context);
                }

                return AppSheet(
                  title: 'Edit',
                  actions:
                      actions?.call(save) ??
                      [
                        AppButton(
                          'Cancel',
                          onPressed: () {
                            pressed.add('cancel');
                            Navigator.pop(context);
                          },
                        ),
                        AppButton('Save', kind: ButtonKind.primary, onPressed: canSave ? save : null),
                      ],
                  children: body,
                );
              }),
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    return pressed;
  }

  testWidgets('Return presses the primary button of a sheet once, and nothing behind it', (tester) async {
    final pressed = await openSheet(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(pressed, ['save']);
    expect(find.text('Edit'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(pressed, ['save', 'page']);
  }, variant: _systems);

  testWidgets('a sheet opens with the keyboard in its first field, and not in an editor', (tester) async {
    var typed = '';
    await openSheet(
      tester,
      body: [
        const SelectionArea(child: Text('read only')),
        AppTextField(label: 'Script', value: '', lines: 4, onChanged: (_) {}),
        AppTextField(label: 'Name', value: '', onChanged: (text) => typed = text),
        AppTextField(label: 'Command', value: '', onChanged: (_) {}),
      ],
    );
    tester.testTextInput.enterText('report');
    expect(typed, 'report');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  }, variant: _systems);

  testWidgets('Enter of the number pad does the same', (tester) async {
    final pressed = await openSheet(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
    await tester.pumpAndSettle();
    expect(pressed, ['save']);
  });

  testWidgets('Return with another key, or held down, presses nothing', (tester) async {
    final pressed = await openSheet(tester, canSave: false);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(pressed, isEmpty, reason: 'the button is disabled, and the page is behind the sheet');
  });

  testWidgets('in a field of one line Return saves, and in one of several it starts a line', (tester) async {
    final pressed = await openSheet(
      tester,
      body: [
        AppTextField(label: 'Command', value: '', lines: 3, onChanged: (_) {}),
        AppTextField(label: 'Name', value: '', onChanged: (_) {}),
      ],
    );
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(pressed, isEmpty);
    await tester.tap(find.byType(TextField).last);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(pressed, ['save']);
  }, variant: _systems);

  testWidgets('a field that uses Return itself, or an input method that does, keeps it', (tester) async {
    final pressed = await openSheet(
      tester,
      body: [
        AppTextField(label: 'Search', value: '', onChanged: (_) {}, onSubmitted: (_) {}),
        AppTextField(label: 'Name', value: '', onChanged: (_) {}),
      ],
    );
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.tap(find.byType(TextField).last);
    await tester.pump();
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'にほ',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(pressed, isEmpty);
  });

  testWidgets('a button that has the focus is pressed in place of the default one', (tester) async {
    final pressed = await openSheet(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(pressed, ['cancel']);
  });

  testWidgets('a sheet with only Close can name it the default, and one with only Cancel has none', (tester) async {
    final closed = await openSheet(tester, actions: (save) => [AppButton('Close', isDefault: true, onPressed: save)]);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(closed, ['save']);
    final cancelled = await openSheet(tester, actions: (save) => [AppButton('Cancel', onPressed: save)]);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(cancelled, isEmpty);
  });

  testWidgets('Return closes a message and answers a question, but never one that removes something', (tester) async {
    final answers = <bool>[];
    await showWidget(
      tester,
      Builder(
        builder: (context) => Column(
          children: [
            AppButton(
              'Fail',
              onPressed: () => showFailure(context, title: 'Failed', message: 'Why'),
            ),
            for (final kind in [ButtonKind.danger, ButtonKind.primary])
              AppButton(
                kind.name,
                onPressed: () async =>
                    answers.add(await confirmDanger(context, title: 'Sure?', message: '', confirm: 'Go', kind: kind)),
              ),
          ],
        ),
      ),
    );
    Future<void> openAndReturn(String button) async {
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    }

    await openAndReturn('Fail');
    expect(find.text('Failed'), findsNothing);
    await openAndReturn('primary');
    expect(answers, [true]);
    await openAndReturn('danger');
    expect(find.text('Sure?'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(answers, [true, false]);
  });
}
