import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/state/app_log.dart';
import 'package:kinhin_app/state/failure_record.dart';

void main() {
  late Directory folder;
  late AppLog log;
  setUp(() {
    folder = Directory.systemTemp.createTempSync('kinhin-failure');
    log = AppLog();
  });
  tearDown(() => folder.deleteSync(recursive: true));

  FailureRecord start() => FailureRecord(log, folder);
  List<String> messages() => [for (final line in log.entries) line.message];

  test('the next start hears of the first failure, once', () {
    start()
      ..note(StateError('one token=abcdef'), StackTrace.fromString('#0 here\n#1 there'))
      ..note(StateError('two'), null);
    expect(messages(), ['unhandled: Bad state: one token=[REDACTED]\n#0 here\n#1 there', 'unhandled: Bad state: two']);
    expect(start().last, 'Bad state: one token=[REDACTED]');
    expect(start().last, isNull);
  });

  test('an app that the user quit has nothing to tell', () {
    start()
      ..note(StateError('one'), null)
      ..clear();
    expect(start().last, isNull);
  });

  test('the same failure again and again is one line', () {
    start()
      ..note(StateError('one'), null)
      ..note(StateError('one'), null);
    expect(messages(), hasLength(1));
  });

  test('text that could not be read is not repeated', () {
    start().note(const FormatException('bad character', 'password of mine', 3), null);
    expect(messages().single, 'unhandled: FormatException: bad character');
  });

  test('without a place for it the app goes on', () {
    FailureRecord(log)
      ..note(StateError('one'), null)
      ..clear();
    expect(messages(), hasLength(1));
    Directory('${folder.path}/${FailureRecord.fileName}/x').createSync(recursive: true);
    start().note(StateError('two'), null);
    expect(messages().last, startsWith('could not remember the failure: '));
  });

  test('a record that stays there is noted', () {
    File('${folder.path}/${FailureRecord.fileName}').writeAsStringSync('old');
    IOOverrides.runZoned(() {
      expect(FailureRecord(log, folder).last, 'old');
    }, createFile: (_) => _Stuck());
    expect(messages().single, 'could not forget the last failure: no');
  });
}

/// A file that cannot be removed.
final class _Stuck implements File {
  @override
  bool existsSync() => true;

  @override
  String readAsStringSync({Object? encoding}) => 'old';

  @override
  void deleteSync({bool recursive = false}) => throw const FileSystemException('no');

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
