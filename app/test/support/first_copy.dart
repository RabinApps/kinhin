import 'dart:io';

import 'package:kinhin_app/desktop/only_copy.dart';

/// The first copy of the app, for a folder: it takes the lock as `main` does, makes garbage, and waits for its input to end.
Future<void> main(List<String> arguments) async {
  await OnlyCopy(Directory(arguments.single)).claim(onOpen: () => stdout.writeln('opened'));
  // Enough for the garbage collector to look at everything more than once.
  var kept = <List<int>>[];
  for (var rounds = 0; rounds < 300; rounds++) {
    if (rounds % 30 == 0) kept = [];
    kept.add(List.filled(1 << 19, rounds));
    await Future<void>.delayed(Duration.zero);
  }
  stdout.writeln('ready');
  await stdin.drain<void>();
  exit(0);
}
