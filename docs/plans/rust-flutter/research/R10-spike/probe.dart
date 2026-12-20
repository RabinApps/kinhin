import 'dart:io';
Future<void> main(List<String> a) async {
  final h = await File(a[0]).open(mode: FileMode.append);
  if (a[1] == 'try') { try { await h.lock(FileLock.exclusive); print('dart File.lock GOT it'); } catch (_) { print('dart File.lock refused'); } return; }
  await h.lock(FileLock.exclusive); stdout.writeln('held'); await stdout.flush(); sleep(Duration(seconds: 3));
}
