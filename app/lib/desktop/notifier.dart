/// The system's notifications.
abstract interface class Notifier {
  /// Shows [notice]. It does nothing when the user or the system does not allow it: nobody is there to be told.
  Future<void> show(Notice notice);
}

/// One notification.
final class Notice {
  /// Creates the notification.
  const Notice({required this.title, required this.body, required this.onOpened});

  /// What it is about.
  final String title;

  /// What happened.
  final String body;

  /// Called when the user clicks it.
  final void Function() onOpened;
}
