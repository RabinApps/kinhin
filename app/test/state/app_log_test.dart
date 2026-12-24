import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/log_buffer.dart';
import 'package:kinhin_app/state/app_log.dart';
import 'package:kinhin_app/state/log_file.dart';
import 'package:kinhin_app/state/log_redactor.dart';

void main() {
  late AppLog log;
  setUp(() => log = AppLog(now: () => DateTime(2026, 5, 4, 3, 2, 1)));

  group('credentials', () {
    test('the shapes are those of the Swift app', () {
      final source = File('../Sources/KinhinKit/Core/LogRedactor.swift').readAsStringSync();
      final specs = source.substring(source.indexOf('let specs'), source.indexOf('// Literals any match'));
      expect(
        [
          for (final rule in credentialShapes)
            '${rule.isCaseSensitive ? '' : '(?i)'}${rule.isDotAll ? '(?s)' : ''}${rule.pattern}',
        ],
        [for (final spec in RegExp('#"(.*?)"#,', dotAll: true).allMatches(specs)) spec[1]!.replaceAll(r'|\z)', r'|$)')],
      );
    });

    test('a token is hidden and the text around it stays', () {
      for (final (text, shown) in [
        ('using ghp_abcdefghijklmnopqrstuvwxyz0123456789 now', 'using [REDACTED] now'),
        ('Authorization: token s3cr3tvalue123', 'Authorization: token [REDACTED]'),
        ("config: --token 'abc123' --name 'kinhin-1'", "config: --token [REDACTED] --name 'kinhin-1'"),
        ('clone https://user:s3cret@example.com/x.git', 'clone https://user:[REDACTED]@example.com/x.git'),
        ('{"token":"AAAA1111BBBB"}', '{"token":[REDACTED]}'),
        ('POST https://hooks.slack.com/services/T0/B0/xyz', 'POST https://hooks.slack.com/services/[REDACTED]'),
        ('-----BEGIN RSA PRIVATE KEY-----\nabc\ndef', '[REDACTED]'),
        ('runner tokens refreshed on https://host:443/org/repo@v1', null),
      ]) {
        expect(log.clean(text), shown ?? text);
      }
    });

    test('what the user typed is hidden, whatever it looks like and however it comes back', () {
      const secret = 'q7 hostile/9zT(!)';
      log.hide(' $secret\n');
      for (final text in [
        'refused: $secret',
        'refused: ${Uri.encodeComponent(secret)}',
        'refused: q7%20hostile%2f9zT%28%21%29',
        for (final user in ['', 'a', 'ab', 'abc']) 'sent ${base64.encode(utf8.encode('$user:$secret'))}',
      ]) {
        final shown = log.clean(text);
        expect(shown, contains('[REDACTED]'), reason: text);
        expect(shown, isNot(contains('hostile')), reason: text);
      }
    });

    test('secrets that overlap leave nothing of either', () {
      log
        ..hide('abcdefgh12')
        ..hide('gh12345678')
        ..hide('short');
      expect(log.clean('x abcdefgh12345678 y, a short one'), 'x [REDACTED] y, a short one');
    });
  });

  test('nothing in a message can act on a terminal or pass for a line', () {
    expect(
      log.clean('a\x1B[31mred\x1B[0m\x1B]0;title\x07b\x9B1mc\x1BPq\x1B\\d\x07e\u202Ef\u2028g\th\ni'),
      'aredbcdef g\th\ni',
    );
    // A token that a sequence splits is whole again when it is looked for.
    expect(log.clean('ghp_abcdefghijklm\x1B[0mnopqrstuvwxyz0123456789'), '[REDACTED]');
  });

  group('the file', () {
    late Directory folder;
    late StringBuffer problems;
    setUp(() {
      folder = Directory.systemTemp.createTempSync('kinhin-log');
      problems = StringBuffer();
    });
    tearDown(() => folder.deleteSync(recursive: true));

    LogFile file({int maxBytes = 1000, int keep = 3}) =>
        LogFile(Directory('${folder.path}/logs'), 'app.log', maxBytes: maxBytes, keep: keep, problems: problems);
    String read(String name) => File('${folder.path}/logs/$name').readAsStringSync();

    test('has the lines in the format of kinhin.log, for its owner only', () {
      AppLog(file: file(), now: () => DateTime(2026, 5, 4, 3, 2, 1))
        ..info('main', 'one')
        ..warn('app', 'two\nmore')
        ..error('app', 'token=abcdef');
      expect(
        read('app.log'),
        '2026-05-04 03:02:01 [info] [main] one\n'
        '2026-05-04 03:02:01 [warn] [app] two\n    more\n'
        '2026-05-04 03:02:01 [error] [app] token=[REDACTED]\n',
      );
      expect(problems.toString(), isEmpty);
      if (Platform.isWindows) return;
      expect(Directory('${folder.path}/logs').statSync().modeString(), 'rwx------');
      expect(File('${folder.path}/logs/app.log').statSync().modeString(), 'rw-------');
    });

    test('goes on after a restart, and makes room when it is full', () {
      file(maxBytes: 10, keep: 2).write('first');
      final again = file(maxBytes: 10, keep: 2)..write('old');
      expect(read('app.log'), 'first\nold\n');
      again.write('second');
      expect((read('app.log'), read('app.log.1')), ('second\n', 'first\nold\n'));
      again
        ..write('third')
        ..write('fourth');
      expect((read('app.log'), read('app.log.1'), read('app.log.2')), ('fourth\n', 'third\n', 'second\n'));
      expect(File('${folder.path}/logs/app.log.3').existsSync(), isFalse);
    });

    test('is emptied when it cannot be set aside', () {
      final full = file(maxBytes: 10)..write('first one');
      Directory('${folder.path}/logs/app.log.1/x').createSync(recursive: true);
      full.write('second');
      expect(read('app.log'), 'second\n');
    });

    test('goes on for a while when a viewer keeps it open, and leaves the older ones alone', () {
      final full = file(maxBytes: 10)
        ..write('first one')
        ..write('second');
      expect(read('app.log.1'), 'first one\n');
      // Takes the place of a file that Windows does not rename.
      Directory('${folder.path}/logs/app.log.0/x').createSync(recursive: true);
      full
        ..write('third')
        ..write('fourth');
      expect((read('app.log'), read('app.log.1')), ('second\nthird\nfourth\n', 'first one\n'));
      full.write('fifth');
      expect((read('app.log'), read('app.log.1')), ('fifth\n', 'first one\n'));
    });

    test('is only ever a file', () {
      Directory('${folder.path}/logs/app.log').createSync(recursive: true);
      file()
        ..write('one')
        ..write('two');
      expect(Directory('${folder.path}/logs/app.log').listSync(), isEmpty);
      expect('not a file'.allMatches('$problems'), hasLength(1));
    });

    test('is never written through a link, and the app says once that it has no log', () {
      final target = File('${folder.path}/other')..writeAsStringSync('mine');
      Directory('${folder.path}/logs').createSync();
      Link('${folder.path}/logs/app.log').createSync(target.path);
      final linked = file()
        ..write('one')
        ..write('two');
      expect(target.readAsStringSync(), 'mine');
      expect('continuing without file logging'.allMatches('$problems'), hasLength(1));
      // It goes on as soon as it can.
      Link('${folder.path}/logs/app.log').deleteSync();
      linked.write('three');
      expect(read('app.log'), 'three\n');
    }, testOn: '!windows');
  });

  test('keeps the lines for the Logs page', () {
    log
      ..info('app', 'one')
      ..error('app', 'two');
    expect([for (final it in log.entries) (it.seq, it.level, it.message)], [(1, 'info', 'one'), (2, 'error', 'two')]);
    expect(logLine(log.entries.first), '2026-05-04 03:02:01 [info] [app] one');
  });
}
