# kinhin app (Flutter)

The desktop app for macOS, Linux and Windows. It replaces the SwiftUI app in `Sources/kinhin-app` once every page is built.

- How it is put together: [flutter-architecture.md](../docs/plans/rust-flutter/flutter-architecture.md)
- How it looks: [flutter-design.md](../docs/plans/rust-flutter/flutter-design.md)
- How to build and test it: "Flutter app" in [CONTRIBUTING.md](../CONTRIBUTING.md)

```bash
KINHIN_DEMO=running flutter run -d linux     # a fleet in memory; or macos, windows
flutter run -d linux                         # the daemon on this machine
../scripts/app-check.sh                      # everything CI runs
```
