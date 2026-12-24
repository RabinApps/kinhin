set -euo pipefail
{{prerequisites}}
if [ ! -x /opt/gitlab-runner/gitlab-runner ]; then
  mkdir -p /opt/gitlab-runner
  cd /opt/gitlab-runner
  {{download}}
  chmod +x gitlab-runner
  ./gitlab-runner --version
fi
echo "linux gitlab-runner v{{version}} installed"
