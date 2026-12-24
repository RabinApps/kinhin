import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/desktop/app_intents.dart';
import 'package:kinhin_app/desktop/channel_app_intents.dart';

/// Answers with what it was asked.
final class _Echo implements IntentActions {
  @override
  Future<String> status() async => 'status';

  @override
  Future<String> start() async => 'start';

  @override
  Future<String> stop() async => 'stop';

  @override
  Future<String> pause() async => 'pause';

  @override
  Future<String> resume() async => throw const IntentFailed('The fleet is busy.');

  @override
  Future<String> doctor() async => 'doctor';

  @override
  Future<String> deleteInstance(String? id, {required bool pauseFirst}) async => 'delete $id, pause first: $pauseFirst';

  @override
  Future<String> diagnoseInstance(String? id) async => 'diagnose $id';

  @override
  Future<String> setAutoResume({required bool on}) async => 'auto-resume: $on';

  @override
  Future<Map<String, String>> instances() async => {'vm-2': 'busy', 'vm-1': 'failed'};
}

void main() {
  const channel = ChannelAppIntents.channel;
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  /// Asks as the runner does. Null when nothing answers the method.
  Future<ByteData?> send(String method, [Object? arguments]) async {
    ByteData? answer;
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall(method, arguments)),
      (data) => answer = data,
    );
    return answer;
  }

  Future<Object?> ask(String method, [Object? arguments]) async =>
      channel.codec.decodeEnvelope((await send(method, arguments))!);

  test('says when it is ready, and then answers each request', () async {
    final sent = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      sent.add(call.method);
      return null;
    });
    expect(await send('status'), isNull, reason: 'the runner must wait');
    const ChannelAppIntents().connect(_Echo());
    await pumpEventQueue();
    expect(sent, ['ready']);

    for (final method in ['status', 'start', 'stop', 'pause', 'doctor']) {
      expect(await ask(method), method);
    }
    expect(await ask('delete', {'id': 'vm-1', 'pauseFirst': true}), 'delete vm-1, pause first: true');
    expect(await ask('delete', {'id': null, 'pauseFirst': false}), 'delete null, pause first: false');
    expect(await ask('diagnose', {'id': 'vm-1'}), 'diagnose vm-1');
    expect(await ask('autoResume', {'on': false}), 'auto-resume: false');
    expect(await ask('instances'), [
      ['vm-2', 'busy'],
      ['vm-1', 'failed'],
    ]);
    expect(await send('reboot'), isNull, reason: 'no such intent');
  });

  test('a failure carries the sentence to say', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    const ChannelAppIntents().connect(_Echo());
    await expectLater(
      ask('resume'),
      throwsA(
        isA<PlatformException>()
            .having((failure) => failure.code, 'code', 'failed')
            .having((failure) => failure.message, 'message', 'The fleet is busy.'),
      ),
    );
    expect('${const IntentFailed('No.')}', 'IntentFailed: No.');
  });
}
