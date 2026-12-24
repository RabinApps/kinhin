import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/desktop/channel_updater.dart';

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = ChannelUpdater.channel;
  const updater = ChannelUpdater();
  final time = DateTime(2026, 12, 24, 9, 10);
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    channel.setMethodCallHandler(null);
  });

  void answer(String method, Object? value) => messenger.setMockMethodCallHandler(channel, (call) async {
    expect(call.method, method);
    return value;
  });

  /// Sends what the runner sends, and gives its answer: null when nobody knows the message.
  Future<ByteData?> tell(String method, [Object? arguments]) async {
    ByteData? reply;
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall(method, arguments)),
      (data) => reply = data,
    );
    return reply;
  }

  test('starts, and says when it checked last', () async {
    answer('start', {'canUpdate': true, 'lastChecked': time.millisecondsSinceEpoch});
    final start = await updater.start();
    expect((start.canUpdate, start.lastChecked), (true, time));
  });

  test('a copy that never checked has no time', () async {
    answer('start', {'canUpdate': true, 'lastChecked': null});
    expect((await updater.start()).lastChecked, isNull);
  });

  test('a copy without a key cannot update itself', () async {
    answer('start', {'canUpdate': false});
    expect((await updater.start()).canUpdate, isFalse);
  });

  test('says whether a check began', () async {
    answer('check', true);
    expect(await updater.check(), isTrue);
    answer('check', false);
    expect(await updater.check(), isFalse);
  });

  group('hears', () {
    late List<Object?> heard;
    setUp(() {
      heard = [];
      updater.listen(
        onFound: heard.add,
        onNone: () => heard.add('none'),
        onFinished: ({failure, lastChecked}) => heard.add((failure, lastChecked)),
      );
    });

    test('what a check found', () async {
      await tell('found', '0.9.3');
      await tell('none');
      expect(heard, ['0.9.3', 'none']);
    });

    test('that a check is over', () async {
      await tell('finished', {
        'message': null,
        'domain': null,
        'code': null,
        'lastChecked': time.millisecondsSinceEpoch,
      });
      expect(heard, [(null, time)]);
    });

    for (final (domain, code, isFailure) in const [
      ('SUSparkleErrorDomain', 1001, false),
      ('SUSparkleErrorDomain', 4007, false),
      ('SUSparkleErrorDomain', 2001, true),
      ('NSURLErrorDomain', 1001, true),
    ]) {
      test('$domain $code, which is ${isFailure ? 'a' : 'no'} failure', () async {
        await tell('finished', {'message': 'You are offline.', 'domain': domain, 'code': code, 'lastChecked': null});
        expect(heard, [(isFailure ? 'You are offline.' : null, null)]);
      });
    }

    test('nothing that it does not know', () async {
      expect(await tell('other'), isNull);
      expect(heard, isEmpty);
    });
  });
}
