import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs before the tests of every file: they measure text in the app's own font, not in the test font's squares.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final font = await File('assets/fonts/Inter.ttf').readAsBytes();
  await (FontLoader('Inter')..addFont(Future.value(ByteData.sublistView(font)))).load();
  await testMain();
}
