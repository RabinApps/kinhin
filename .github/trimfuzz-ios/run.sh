#!/bin/bash
# Builds one example app for the iOS simulator, as it is and with a bug on purpose, and lets trimfuzz loose on both.
#   run.sh native|RnApp|flutter|capacitor
# TRIMFUZZ is the trimfuzz program, OUT the folder for everything it says.
set -euo pipefail
app=$1
here=$(cd "$(dirname "$0")" && pwd)
examples=$(cd "$here/../../examples" && pwd)
mkdir -p "$OUT"
note() { echo "$*" | tee -a "$OUT/summary.txt"; }

newest() { xcrun simctl list devices available --json | jq -r '[.devices | to_entries[] | select(.key | contains(".iOS-")) | .value[] | select(.name | startswith("iPhone"))] | last | .udid // empty'; }

boot() {
    xcodebuild -version | tee "$OUT/xcode.txt"
    xcrun simctl list runtimes | tee -a "$OUT/xcode.txt"
    id=$(newest)
    if [ -z "$id" ]; then
        # Apple's own download of the simulator runtime, several GB.
        note "no iPhone simulator here, downloading the iOS platform"
        xcodebuild -downloadPlatform iOS
        id=$(newest)
    fi
    xcrun simctl boot "$id" || true
    xcrun simctl bootstatus "$id" >/dev/null
    note "simulator: $(xcrun simctl list devices | grep "$id" | xargs)"
}

xcode() { xcodebuild "$@" -sdk iphonesimulator ARCHS=arm64 ONLY_ACTIVE_ARCH=YES -quiet build; }

# Once, before the first build.
prepare() {
    cd "$examples/$1"
    case $app in
        native) command -v xcodegen >/dev/null || brew install xcodegen; xcodegen generate ;;
        RnApp) npm ci --no-audit --no-fund; (cd ios && pod install) ;;
        flutter) command -v flutter >/dev/null || brew install --cask flutter; flutter --version | tee -a "$OUT/xcode.txt"; flutter pub get ;;
        capacitor) npm ci --no-audit --no-fund ;;
    esac
}

build() {
    case $app in
        native) xcode -project IosNativeApp.xcodeproj -scheme IosNativeApp -configuration Debug -derivedDataPath build ;;
        RnApp) xcode -workspace ios/RnApp.xcworkspace -scheme RnApp -configuration Release -derivedDataPath ios/build ;;
        flutter)
            # Without the define, Flutter sends errors to its debugger only, and the log that trimfuzz reads stays empty.
            flutter build ios --simulator --debug --dart-define=flutter.inspector.structuredErrors=false ;;
        capacitor) npm run build; npx cap sync ios; xcode -project ios/App/App.xcodeproj -scheme App -configuration Debug -derivedDataPath ios/App/build ;;
    esac
}

# Runs trimfuzz on one version of the app, and keeps what it says and how it ends.
trim() {
    local which=$1 code=0
    shift
    "$TRIMFUZZ" --config "$OUT/$which/trimfuzz.toml" --allow-network "$@" > "$OUT/$which/$1.txt" 2>&1 || code=$?
    echo "$app $which $1: exit $code" >> "$OUT/summary.txt"
}

fuzz() {
    local which=$1 seconds=$2 saved
    mkdir -p "$OUT/$which"
    cat > "$OUT/$which/trimfuzz.toml" <<TOML
[[ios]]
name = "app"
bundle_id = "$bundle"
app = "$PWD/$built"
actions = 40
TOML
    xcrun simctl install booted "$built"
    xcrun simctl launch booted "$bundle" >> "$OUT/summary.txt" 2>&1 || true
    sleep 8
    xcrun simctl io booted screenshot "$OUT/$which.png" >/dev/null 2>&1 || true
    sips -Z 700 -s format jpeg "$OUT/$which.png" --out "$OUT/$which.jpg" >/dev/null 2>&1 || true
    trim "$which" fuzz --seed 1 --time "$seconds"
    saved=$(ls "$OUT/$which/.trimfuzz/app/failures" 2>/dev/null | head -1 || true)
    if [ -n "$saved" ]; then
        trim "$which" replay app
        trim "$which" minimize app "$saved" --time 240
    fi
}

case $app in
    native) folder=ios_native_app bundle=com.example.iosnativeapp built=build/Build/Products/Debug-iphonesimulator/IosNativeApp.app source=App/IosNativeApp.swift broken=native.swift ;;
    RnApp) folder=RnApp bundle=org.reactjs.native.example.RnApp built=ios/build/Build/Products/Release-iphonesimulator/RnApp.app source=App.tsx broken=App.tsx ;;
    flutter) folder=flutter_app bundle=com.example.flutterApp built=build/ios/iphonesimulator/Runner.app source=lib/main.dart broken=main.dart ;;
    capacitor) folder=capacitor_app bundle=com.example.capacitorapp built=ios/App/build/Build/Products/Debug-iphonesimulator/App.app source=src/index.html broken=index.html ;;
esac

boot
prepare "$folder"
build
fuzz as-it-is 90
cp "$here/broken/$broken" "$source"
build
since=$(date +%s)
fuzz broken 180
# What the app really wrote to the log, to compare with what trimfuzz read.
xcrun simctl spawn booted log show --style ndjson --info --debug --start "@$since" --predicate "process == \"$(basename "$built" .app)\"" > "$OUT/all.ndjson" 2>&1 || true
grep -E "flutter: |Unhandled Exception" "$OUT/all.ndjson" | head -200 > "$OUT/app-log.ndjson" || true
gzip -f "$OUT/all.ndjson"
note "done"
