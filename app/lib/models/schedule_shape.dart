/// What a cron expression means, where a short sentence can say it.
sealed class ScheduleShape {
  const ScheduleShape();

  /// Reads [expression]. Null when it is not one of the simple ones; then the expression itself is the clearest text.
  static ScheduleShape? of(String expression) {
    final fields = expression.trim().split(RegExp(r'\s+'));
    if (fields case [final minute, final hour, final day, '*', final weekday]) {
      final m = _number(minute, 59);
      final h = _number(hour, 23);
      if (m == 0 && hour == '*' && day == '*' && weekday == '*') return const Hourly();
      if ((hour, day, weekday) == ('*', '*', '*') && minute.startsWith('*/')) {
        final step = _number(minute.substring(2), 30);
        // Any other step makes a shorter gap at the full hour.
        return step != null && step > 1 && 60 % step == 0 ? EveryMinutes(step) : null;
      }
      if (m == null || h == null) return null;
      return switch ((day, weekday)) {
        ('*', '*') => Daily(h, m),
        ('*', '1-5') => Weekdays(h, m),
        ('*', _) when _number(weekday, 7) != null => Weekly(_number(weekday, 7)! % 7, h, m),
        ('1', '*') => Monthly(h, m),
        _ => null,
      };
    }
    return null;
  }

  static int? _number(String text, int max) {
    final value = RegExp(r'^\d{1,2}$').hasMatch(text) ? int.parse(text) : null;
    return value == null || value > max ? null : value;
  }
}

/// At the same distance all day.
final class EveryMinutes extends ScheduleShape {
  /// Creates the shape.
  const EveryMinutes(this.minutes);

  /// The distance.
  final int minutes;
}

/// At every full hour.
final class Hourly extends ScheduleShape {
  /// Creates the shape.
  const Hourly();
}

/// At one time of the day.
sealed class AtTime extends ScheduleShape {
  const AtTime(this.hour, this.minute);

  /// The hour, from 0 to 23.
  final int hour;

  /// The minute.
  final int minute;
}

/// Every day.
final class Daily extends AtTime {
  /// Creates the shape.
  const Daily(super.hour, super.minute);
}

/// From Monday to Friday.
final class Weekdays extends AtTime {
  /// Creates the shape.
  const Weekdays(super.hour, super.minute);
}

/// On one day of the week.
final class Weekly extends AtTime {
  /// Creates the shape.
  const Weekly(this.day, super.hour, super.minute);

  /// The day, from Sunday as 0.
  final int day;
}

/// On the first day of the month.
final class Monthly extends AtTime {
  /// Creates the shape.
  const Monthly(super.hour, super.minute);
}
