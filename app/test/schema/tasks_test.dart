import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  test('an interval is written with the largest unit that divides it, and read back', () {
    const written = {'2w': 1209600, '1d': 86400, '6h': 21600, '30m': 1800, '90s': 90, '25h': 90000};
    written.forEach((text, seconds) {
      expect(ConfiguredTaskSchedule(everySeconds: seconds).every, text);
      expect(intervalSeconds(' $text '), seconds);
    });
    expect(const ConfiguredTaskSchedule(cron: '0 2 * * *').every, isNull);
    for (final wrong in ['', '6', 'h', '6 h', '-6h', '1.5h', '6y', '99999999999h']) {
      expect(intervalSeconds(wrong), isNull, reason: wrong);
    }
  });

  test('what is not known of a task stays as the daemon says it', () {
    final task = ConfiguredTask.fromJson({
      ...taskWith(name: 'a', run: 'b').toJson(),
      'isolation': 'enclave',
      'runtime': 'moon',
      'profile': 'zig',
      'concurrency': 'race',
      'missed': 'shrug',
    });
    expect((task.level.raw, task.runsIn?.raw, task.allows.raw), ('enclave', 'moon', 'zig'));
    expect((task.whenOverlapping.raw, task.whenMissed.raw), ('race', 'shrug'));
    expect(ConfigTaskIsolation.known, isNot(contains(task.level)));
    expect(taskWith(name: 'a', run: 'b').runsIn, isNull);
  });
}
