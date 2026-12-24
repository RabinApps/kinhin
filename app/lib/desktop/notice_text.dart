/// The daemon's words, made safe for a system's notifications.
extension NoticeText on String {
  /// Without the control characters that a tool's output may hold, colors among them. Windows refuses a notification
  /// with one, and D-Bus a text with a zero.
  String get withoutControls =>
      replaceAll(RegExp('\u001b\\[[0-9;]*[A-Za-z]'), '').replaceAll(RegExp('[\u0000-\u0008\u000b-\u001f\u007f]'), '');

  /// For a Linux desktop that reads `<b>` and `&amp;` in the body as markup.
  String get asMarkup => replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
}
