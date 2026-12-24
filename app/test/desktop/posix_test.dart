@TestOn('!windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/desktop/posix.dart' as posix;

void main() {
  test('the system tells who the user is and where they may write', () {
    final folder = Directory.systemTemp.createTempSync('kinhin-posix');
    addTearDown(() => folder.deleteSync(recursive: true));
    expect(posix.userId(), int.parse('${Process.runSync('id', ['-u']).stdout}'.trim()));
    expect(posix.canWrite(folder.path), isTrue);
    expect(posix.canWrite('${folder.path}/none'), isFalse);
  });
}
