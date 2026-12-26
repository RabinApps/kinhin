# No runner template in this guest: download GitHub's newest runner instead of aborting. GitHub refuses old ones, so no
# version is fixed here.
rm -rf "$kinhin_template_home/.kinhin-runner-download-{{index}}"
mkdir -p "$kinhin_template_home/.kinhin-runner-download-{{index}}"
cd "$kinhin_template_home/.kinhin-runner-download-{{index}}"
if [ "$(uname -s)" = Linux ]; then kinhin_platform=linux-arm64; else kinhin_platform=osx-arm64; fi
kinhin_release="$(curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://api.github.com/repos/actions/runner/releases/latest' || true)"
kinhin_version="$(printf '%s\n' "$kinhin_release" | grep -Eo '"tag_name": *"v[0-9]+(\.[0-9]+)+"' | head -1 | cut -d'"' -f4 | cut -c2- || true)"
if [ -z "$kinhin_version" ]; then
  echo "error: GitHub did not say which version of its runner is the newest; refusing to install" >&2
  exit 1
fi
{{download}}
tar xzf runner.tar.gz
rm -f runner.tar.gz
cd - >/dev/null
$kinhin_sudo cp -a "$kinhin_template_home/.kinhin-runner-download-{{index}}"/. {{directory}}/
rm -rf "$kinhin_template_home/.kinhin-runner-download-{{index}}"
