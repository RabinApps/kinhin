# Shared Flutter UI design

Source for `design/kinhin-flutter.fig`: the one design system and every existing page of the planned Flutter app for macOS, Linux and
Windows (no new pages: each frame mirrors a page in `design/kinhin-app.fig`). `design/kinhin-app.fig` stays the macOS (HIG) design of the current SwiftUI app and is not touched.

```bash
node design/src/flutter/build.mjs                 # every frame, light and dark; writes design/exports/flutter/*.png
node design/src/flutter/build.mjs "Fleet / Paused" # frames whose name starts with this
openpencil lint design/kinhin-flutter.fig
```

Rules: Inter only (the CLI bundles it), one blue accent, solid fills, no gradients, no vendor logos (OS is a labelled dot). Same
layout, components and copy on every OS; only the window chrome (control side, title bar), tray flyout and shortcut hints
(Cmd or Ctrl) adapt. `lib.js` holds tokens, components and the shell, `screens.js` the screens, `tokens.js` the token sheet.
