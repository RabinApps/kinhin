/// What the app asks of the desktop around it. The daemon has no part in this.
abstract interface class Desktop {
  /// Opens [address] in the browser. False when nothing could open it.
  Future<bool> openLink(Uri address);

  /// Opens a file or folder of this machine with its usual app. False when nothing could open it.
  Future<bool> openPath(String path);

  /// The architecture of this machine, in Docker's words: `arm64` or `amd64`.
  String get architecture;

  /// Lets the user choose a file, of the kinds in [extensions] if there are any (without the dot). Null when they
  /// change their mind.
  Future<String?> chooseFile({List<String> extensions});

  /// Lets the user choose a folder. Null when they change their mind.
  Future<String?> chooseFolder();
}
