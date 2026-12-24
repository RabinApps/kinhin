import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/desktop/notice_text.dart';
import 'package:kinhin_app/desktop/notifier.dart';
import 'package:kinhin_app/desktop/shown_notices.dart';

void main() {
  test('a click finds its own notification, once', () {
    final opened = <String>[];
    Notice notice(String title) => Notice(title: title, body: '', onOpened: () => opened.add(title));
    final shown = ShownNotices(1000);
    expect([shown.add(notice('a')), shown.add(notice('b'))], [1001, 1002]);
    for (final id in ['1002', '1002', '1000', 'x', '', null]) {
      shown.open(id);
    }
    expect(opened, ['b']);
    shown.open('1001');
    expect(opened, ['b', 'a']);
  });

  test('forgets the oldest notifications', () {
    var opened = 0;
    final shown = ShownNotices(0);
    for (var i = 0; i <= ShownNotices.limit; i++) {
      shown.add(Notice(title: '', body: '', onOpened: () => opened++));
    }
    shown
      ..open('1')
      ..open('2');
    expect(opened, 1);
  });

  test('a body holds no control characters, and no markup where that would be read', () {
    expect('\u001b[1;31merror\u001b[0m:\u0000 a\tb\nc\r — é'.withoutControls, 'error: a\tb\nc — é');
    expect('run <b> & "go"'.asMarkup, 'run &lt;b&gt; &amp; "go"');
  });
}
