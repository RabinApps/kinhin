# Shared Flutter UI design

Source for `design/kinhin-flutter.fig`: the one design system and every existing page of the planned Flutter app for macOS, Linux and
Windows (no new pages: each frame mirrors a page in `design/kinhin-app.fig`). `design/kinhin-app.fig` stays the macOS (HIG) design of the current SwiftUI app and is not touched.

```bash
node design/src/flutter/build.mjs                 # every frame, light and dark; writes design/exports/flutter/*.png
node design/src/flutter/build.mjs "Fleet / Paused" # frames whose name starts with this
node design/src/flutter/build.mjs "Narrow 350"     # every page at the minimum window width
node design/src/flutter/build.mjs "Settings updates" # the Updates card in every state, and the navigation's badge
node design/src/flutter/build.mjs "Settings launch" # the Launch card in every state, at 1000, 650 and 350
node design/src/flutter/build.mjs "Connection banners" "Settings daemon" # the app without a daemon, at 1000, 650 and 350
node design/src/flutter/build.mjs "Isolation / " "Tasks / Cannot run" # what the daemon cannot check, refuses or cannot run
node design/src/flutter/build.mjs "Isolation / Waiting" "Runtimes / Apple" # what newer daemons answer
node design/src/flutter/build.mjs "Sheet / New Task from" "Sheet / Check" "Confirm / Stop" # a source and a check in the form of a task
node design/src/flutter/build.mjs "Updates by command" # the Updates card on Linux and Windows, in every state
openpencil lint design/kinhin-flutter.fig
```

Rules: Inter only (the CLI bundles it), one blue accent, solid fills, no gradients, no vendor logos (OS is a labelled dot; a runtime on Fleet and Runtimes is one of
our own drawings in a tinted tile, always beside its name: laptop for macOS, penguin for Linux, stacked containers for Docker, desktop screen for Host). Same
layout, components and copy on every OS; only the window chrome (control side, title bar), tray flyout and shortcut hints
(Cmd or Ctrl) adapt. `lib.js` holds tokens, components and the shell, `screens.js` the screens, `sheets.js` the sheets and edge states, `narrow.js` the
350 px layout, `wide.js` the 650, 1440 and 1920 layouts from the same page builders, `tokens.js` the token sheet,
`launch.js` Settings > Launch in every state, the login alert, the notifications and the Mac app menu,
`updates.js` Settings > Updates in every state, on macOS and on Linux and Windows, and the navigation while a release waits,
`daemon.js` the banner about the daemon that every page has and Settings > Daemon mode, in every state,
`setup.js` setup step 2 once the tools are there,
`unchecked.js` what the daemon cannot check, save or run, and an account that `strict` refuses,
`answers.js` what newer daemons answer: Apple container beside Docker, the command that removes the sandbox users, a consent that
waits, a paused fleet, words on Linux,
`checks.js` a task made from a source, and its check in every state,
`signals.js` a start that is tried again, a changed `config.yaml`, a run that waits, an address or a token to repair, Tart under a daemon that makes no images, and jobs that wait for one. The width classes and the 350 × 500 minimum are in
[flutter-design.md](../../../docs/plans/rust-flutter/flutter-design.md). Monospace text is Roboto Mono, which the CLI downloads; offline, register the font in the CLI's
`BUNDLED_FONTS` as `design/src/headless-fonts.py` does for SF Pro.
