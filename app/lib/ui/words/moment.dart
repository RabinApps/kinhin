import 'package:material_ui/material_ui.dart';

/// Writes points in time as the user's language does.
extension Moment on BuildContext {
  /// The day and the time of [time]: "Dec 24, 2026, 9:10 AM".
  String moment(DateTime time) => '${MaterialLocalizations.of(this).formatShortDate(time)}, ${clock(time)}';

  /// The time of [time]: "9:10 AM".
  String clock(DateTime time) => MaterialLocalizations.of(this)
      .formatTimeOfDay(TimeOfDay.fromDateTime(time), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(this));
}
