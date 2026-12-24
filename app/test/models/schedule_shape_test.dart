import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/schedule_shape.dart';

void main() {
  test('reads the simple expressions', () {
    expect(ScheduleShape.of(' 0  * * * * '), isA<Hourly>());
    expect((ScheduleShape.of('*/15 * * * *')! as EveryMinutes).minutes, 15);
    final shapes = [
      for (final text in const ['30 4 * * *', '0 9 * * 1-5', '15 23 1 * *']) ScheduleShape.of(text)! as AtTime,
    ];
    expect(shapes, [isA<Daily>(), isA<Weekdays>(), isA<Monthly>()]);
    expect([for (final shape in shapes) (shape.hour, shape.minute)], [(4, 30), (9, 0), (23, 15)]);
    for (final (text, day) in const [('0 9 * * 1', 1), ('0 9 * * 0', 0), ('0 9 * * 7', 0)]) {
      expect((ScheduleShape.of(text)! as Weekly).day, day);
    }
  });

  test('leaves the others as they are', () {
    for (final text in const [
      '',
      '0 2 * *',
      '*/7 * * * *',
      '*/1 * * * *',
      '*/x * * * *',
      '*/5 2 * * *',
      '0 */2 * * *',
      '60 2 * * *',
      '0 24 * * *',
      '0 2 * 1 *',
      '0 2 1 * 1', //
      '0 2 2 * *', '0 2 * * 1,3', '0 2 * * 8', '5 * * * *', '@daily',
    ]) {
      expect(ScheduleShape.of(text), isNull, reason: text);
    }
  });
}
