set -euo pipefail
{{prerequisites}}
mkdir -p /opt/actions-runner
cd /opt/actions-runner
if [ ! -x config.sh ]; then
  if [ ! -x ./config.sh ]; then
    {{download}}
    tar xzf runner.tar.gz
    rm runner.tar.gz
    ./bin/installdependencies.sh || echo "warning: installdependencies.sh reported issues"
  fi
fi
cd /opt/actions-runner
for index in {2..10}; do
  mkdir -p "/opt/actions-runner-$index"
  cp -a /opt/actions-runner/. "/opt/actions-runner-$index/"
done
echo "linux actions-runner v{{version}} installed"
