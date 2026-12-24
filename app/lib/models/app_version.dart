/// The version of this app.
final class AppVersion {
  /// Creates the version. An empty [text] is a build that was given none, such as one made while developing.
  const AppVersion(this.text);

  /// The version, such as `1.8.0`.
  final String text;

  /// Whether a daemon of version [daemon] belongs to another version of the app. Unknown counts as no.
  bool differsFrom(String daemon) => text.isNotEmpty && text != daemon;
}
