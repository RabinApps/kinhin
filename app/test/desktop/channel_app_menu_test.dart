import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/desktop/app_menu.dart';
import 'package:kinhin_app/desktop/channel_app_menu.dart';

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(ChannelAppMenu.channel, null));

  test('sends the menus, and answers a chosen row', () async {
    final sent = <MethodCall>[];
    messenger.setMockMethodCallHandler(ChannelAppMenu.channel, (call) async {
      sent.add(call);
      return null;
    });
    final chosen = <String>[];
    ChannelAppMenu().show([
      AppMenuSection('kinhin', [
        const AppMenuRow.system('About', SystemCommand.about),
        const AppMenuLine(),
        AppMenuRow('Settings…', onChosen: () => chosen.add('settings'), shortcut: ','),
        const AppMenuRow.system('Hide Others', SystemCommand.hideOthers, shortcut: 'h', withOption: true),
      ]),
      AppMenuSection('Help', [AppMenuRow('Support', onChosen: () => chosen.add('support'))], role: AppMenuRole.help),
    ]);
    Map<String, Object?> row(String text, {int? action, String? command, String? shortcut, bool option = false}) => {
      'text': text,
      'action': action,
      'command': command,
      'shortcut': shortcut,
      'option': option,
      'shift': false,
    };
    expect(sent.single.method, 'show');
    expect(sent.single.arguments, [
      {
        'title': 'kinhin',
        'role': null,
        'entries': [
          row('About', command: 'about'),
          null,
          row('Settings…', action: 0, shortcut: ','),
          row('Hide Others', command: 'hideOthers', shortcut: 'h', option: true),
        ],
      },
      {
        'title': 'Help',
        'role': 'help',
        'entries': [row('Support', action: 1)],
      },
    ]);

    await messenger.handlePlatformMessage(
      ChannelAppMenu.channel.name,
      ChannelAppMenu.channel.codec.encodeMethodCall(const MethodCall('chosen', 1)),
      null,
    );
    expect(chosen, ['support']);
  });
}
