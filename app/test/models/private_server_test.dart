import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/private_server.dart';

void main() {
  test('tells private servers from public ones as the daemon does', () {
    // The daemon's own test table, so that the two rules stay one.
    final source = File('../crates/kinhin-fleet/src/settings/network.rs').readAsStringSync();
    final rows = [...RegExp(r'\("([^"]+)", (?:None|Some\("([^"]+)"\))\)').allMatches(source)];
    expect(rows, hasLength(greaterThan(15)));
    for (final row in rows) {
      expect(privateHost(row[1]), row[2], reason: row[1]);
    }
  });

  test('knows the same suffixes as the daemon', () {
    final source = File('../crates/kinhin-fleet/src/settings/network.rs').readAsStringSync();
    final list = RegExp(r'LOCAL_SUFFIXES[^=]*= \[([^\]]+)\]').firstMatch(source)![1]!;
    final suffixes = [for (final suffix in RegExp('"([^"]+)"').allMatches(list)) suffix[1]!];
    expect(suffixes, hasLength(5));
    for (final suffix in suffixes) {
      expect(privateHost('https://git.acme$suffix'), 'git.acme$suffix');
    }
    expect(privateHost('0.0.0.0'), '0.0.0.0');
  });

  test("a forge's own service is public", () => expect(privateHost(null), isNull));
}
