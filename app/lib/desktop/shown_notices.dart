import 'notifier.dart';

/// The notifications that were shown, so that a click finds what it opens. The system only gives back a number.
final class ShownNotices {
  /// Creates the list. Its numbers start at [_lastId], which should be new in each run: the system may still show the
  /// notifications of the run before, and replaces one that has the same number.
  ShownNotices(this._lastId);

  /// How many it remembers. The oldest go first.
  static const limit = 100;

  int _lastId;
  final Map<int, Notice> _notices = {};

  /// Remembers [notice] and gives it a number.
  int add(Notice notice) {
    _notices[++_lastId] = notice;
    if (_notices.length > limit) _notices.remove(_notices.keys.first);
    return _lastId;
  }

  /// The user clicked the notification with the number [id], as the system wrote it down. An unknown one opens nothing.
  void open(String? id) => _notices.remove(int.tryParse(id ?? ''))?.onOpened();
}
