#!/bin/bash
# Bakes a JDK and the Android SDK + NDK into a Linux container image, so Gradle builds run with no per-job install.
#
# Point a pool's `provision_script` under `container.pools:` (or `kinhin image prepare --container --provision-script`)
# at this file, so only that pool's image carries the SDK.
# It runs once, as root, in a Debian/Ubuntu image, after the runner agents install. See docs/toolchains.md
# ("Android SDK on Linux"). Edit the versions below to change them: kinhin runs this file as it is and does not
# pass your shell's environment into the image.
set -euo pipefail

ANDROID_API_LEVEL=34
ANDROID_BUILD_TOOLS=34.0.0
ANDROID_NDK_VERSION=26.1.10909125
JAVA_VERSION=17
# Google's command-line tools bundle (the number is the build, not the SDK level).
CMDLINE_TOOLS_BUILD=11076708

ANDROID_HOME=/opt/android-sdk

# NDK r26 ships Linux x86_64 host tools only (arm64 hosts arrive in r31), so refuse an arm64 image up front. Run the
# pool as `platform: linux/amd64`, or move ANDROID_NDK_VERSION to r31 or later (checking its `clang` runs) for native arm64.
if [ "$(uname -m)" != "x86_64" ]; then
  echo "error: NDK ${ANDROID_NDK_VERSION} needs an x86_64 image; set the pool's platform to linux/amd64" >&2
  exit 1
fi
export DEBIAN_FRONTEND=noninteractive

# The JDK comes first: sdkmanager is a Java program.
apt-get update -qq
apt-get install -y -qq --no-install-recommends ca-certificates unzip wget "openjdk-${JAVA_VERSION}-jdk-headless"
JAVA_HOME="$(dirname "$(dirname "$(readlink -f "$(command -v javac)")")")"

# cmdline-tools must sit at cmdline-tools/latest, or sdkmanager refuses to find its SDK root.
if [ ! -x "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" ]; then
  tmp="$(mktemp -d)"
  wget -q "https://dl.google.com/android/repository/commandlinetools-linux-${CMDLINE_TOOLS_BUILD}_latest.zip" \
    -O "$tmp/tools.zip"
  unzip -q "$tmp/tools.zip" -d "$tmp"
  mkdir -p "$ANDROID_HOME/cmdline-tools"
  rm -rf "$ANDROID_HOME/cmdline-tools/latest"
  mv "$tmp/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
  rm -rf "$tmp"
fi

SDKMANAGER="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
export JAVA_HOME
# `yes` ends with SIGPIPE once sdkmanager stops reading; that is not a failure.
yes | "$SDKMANAGER" --sdk_root="$ANDROID_HOME" --licenses >/dev/null || true
"$SDKMANAGER" --sdk_root="$ANDROID_HOME" \
  "platform-tools" "platforms;android-${ANDROID_API_LEVEL}" "build-tools;${ANDROID_BUILD_TOOLS}" \
  "ndk;${ANDROID_NDK_VERSION}" >/dev/null

# Environment for every runner login shell (the same mechanism kinhin uses for its own toolchains).
cat >/etc/profile.d/kinhin-android.sh <<PROFILE
export JAVA_HOME="$JAVA_HOME"
export ANDROID_HOME="$ANDROID_HOME"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export ANDROID_NDK_HOME="$ANDROID_HOME/ndk/${ANDROID_NDK_VERSION}"
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:\$PATH"
PROFILE

# Output lands in `kinhin logs` as an audit trail, and a missing piece fails the bake instead of the first job.
java -version
"$SDKMANAGER" --sdk_root="$ANDROID_HOME" --list_installed
test -d "$ANDROID_HOME/ndk/${ANDROID_NDK_VERSION}"
"$ANDROID_HOME/ndk/${ANDROID_NDK_VERSION}/toolchains/llvm/prebuilt/linux-x86_64/bin/clang" --version
test -d "$ANDROID_HOME/platforms/android-${ANDROID_API_LEVEL}"
