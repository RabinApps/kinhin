# Flutter SDK (git install into /opt/flutter; blobless clone keeps history + tags small). /opt is
# root's, so the directory is made and handed to the installing user first (a tart guest installs
# as its admin user through sudo; a container bake runs as root).
flutter_ref={{version}}
if [ ! -x /opt/flutter/bin/flutter ]; then
  {{sudo}}mkdir -p /opt/flutter && {{sudo}}chown "$(id -u):$(id -g)" /opt/flutter
  git clone --filter=blob:none https://github.com/flutter/flutter.git /opt/flutter
fi
git -C /opt/flutter fetch --tags --force --quiet origin
if git -C /opt/flutter rev-parse --verify --quiet "origin/$flutter_ref" >/dev/null; then
  git -C /opt/flutter checkout --quiet -B "$flutter_ref" "origin/$flutter_ref"
else
  git -C /opt/flutter checkout --quiet "$flutter_ref"
fi
# PATH for this script and for every runner login shell
export PATH="/opt/flutter/bin:$PATH"
printf '%s\n' 'export PATH="/opt/flutter/bin:$PATH"' | {{sudo}}tee /etc/profile.d/kinhin-flutter.sh >/dev/null
# fetch the Dart SDK plus web and Linux-desktop artifacts now, not during the first job
flutter config --no-analytics --no-cli-animations >/dev/null 2>&1 || true
flutter --version
flutter precache --universal --web --linux
