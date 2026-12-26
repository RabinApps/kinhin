/// Why a reference cannot be a base image.
enum BaseImageProblem {
  /// There is no text.
  empty,

  /// It would be read as an option.
  leadingDash,

  /// It would be read as several arguments.
  containsSpace,

  /// Its digest is not 64 lowercase hex characters.
  badDigest,
}

/// The base images the app offers for one purpose. Any other image can still be typed.
enum ImageCatalog {
  /// What a Linux container image is built on.
  linuxContainer(_containers, 'ubuntu:24.04'),

  /// What a Windows container image is built on.
  windowsContainer(_windows, 'mcr.microsoft.com/windows/servercore:ltsc2022'),

  /// What a Tart VM is built on.
  tart({..._macs, ..._tartLinux}, 'ghcr.io/cirruslabs/macos-tahoe-base:latest'),

  /// What a Linux Tart VM is built on.
  tartLinux(_tartLinux, defaultTartLinux);

  const ImageCatalog(this.entries, this.usual);

  /// Each image with its title. The titles are product names, the same in every language.
  final Map<String, String> entries;

  /// The one in use when the file names none.
  final String usual;

  /// Whether the file leaves [usual] out. For Linux on Tart it must name it, since Tart's own default is macOS.
  bool get omitsUsual => this != tartLinux;

  /// Whether an image can be pinned to the version its registry serves, which only Tart needs.
  bool get canPin => this == tart || this == tartLinux;

  /// What to write for [reference]; null to write nothing.
  String? stored(String reference) => omitsUsual && reference == usual ? null : reference;

  /// Why [reference] cannot be used; null when it can.
  BaseImageProblem? problemWith(String reference) {
    if (reference.isEmpty) return BaseImageProblem.empty;
    if (reference.startsWith('-')) return BaseImageProblem.leadingDash;
    if (reference.contains(RegExp(r'\s'))) return BaseImageProblem.containsSpace;
    final digest = reference.indexOf(_digestMark);
    if (!canPin || digest < 0) return null;
    final hex = reference.substring(digest + _digestMark.length);
    return RegExp(r'^[0-9a-f]{64}$').hasMatch(hex) ? null : BaseImageProblem.badDigest;
  }

  /// Whether [reference], pinned or not, is one of the Linux images for Tart. Nobody can tell what is in another one.
  static bool isTartLinux(String? reference) => _tartLinux.containsKey(reference?.split(_digestMark).first);

  /// The Linux image Tart starts with.
  static const defaultTartLinux = 'ghcr.io/cirruslabs/ubuntu:latest';

  static const _digestMark = '@sha256:';

  static const _containers = {
    'ubuntu:26.04': 'Ubuntu 26.04',
    'ubuntu:24.04': 'Ubuntu 24.04',
    'ubuntu:22.04': 'Ubuntu 22.04',
    'debian:13': 'Debian 13',
    'debian:13-slim': 'Debian 13 slim',
    'debian:12': 'Debian 12',
    'debian:12-slim': 'Debian 12 slim',
  };

  /// Those with Windows PowerShell, which Nano Server lacks.
  static const _windows = {
    'mcr.microsoft.com/windows/servercore:ltsc2025': 'Windows Server Core 2025',
    'mcr.microsoft.com/windows/servercore:ltsc2022': 'Windows Server Core 2022',
    'mcr.microsoft.com/windows/server:ltsc2025': 'Windows Server 2025',
    'mcr.microsoft.com/windows/server:ltsc2022': 'Windows Server 2022',
  };

  static const _macs = {
    'ghcr.io/cirruslabs/macos-golden-gate-base:latest': 'macOS 27 Golden Gate (base)',
    'ghcr.io/cirruslabs/macos-golden-gate-vanilla:latest': 'macOS 27 Golden Gate (vanilla)',
    'ghcr.io/cirruslabs/macos-golden-gate-xcode:latest': 'macOS 27 Golden Gate (Xcode)',
    'ghcr.io/cirruslabs/macos-tahoe-base:latest': 'macOS 26 Tahoe (base)',
    'ghcr.io/cirruslabs/macos-tahoe-vanilla:latest': 'macOS 26 Tahoe (vanilla)',
    'ghcr.io/cirruslabs/macos-tahoe-xcode:latest': 'macOS 26 Tahoe (Xcode)',
    'ghcr.io/cirruslabs/macos-sequoia-base:latest': 'macOS 15 Sequoia (base)',
    'ghcr.io/cirruslabs/macos-sequoia-vanilla:latest': 'macOS 15 Sequoia (vanilla)',
    'ghcr.io/cirruslabs/macos-sequoia-xcode:latest': 'macOS 15 Sequoia (Xcode)',
    'ghcr.io/cirruslabs/macos-sonoma-base:latest': 'macOS 14 Sonoma (base)',
    'ghcr.io/cirruslabs/macos-sonoma-vanilla:latest': 'macOS 14 Sonoma (vanilla)',
    'ghcr.io/cirruslabs/macos-sonoma-xcode:latest': 'macOS 14 Sonoma (Xcode)',
  };

  static const _tartLinux = {
    'ghcr.io/cirruslabs/ubuntu:latest': 'Ubuntu (latest)',
    'ghcr.io/cirruslabs/debian:latest': 'Debian (latest)',
    'ghcr.io/cirruslabs/fedora:latest': 'Fedora (latest)',
  };
}
