set -euo pipefail
{{prerequisites}}
mkdir -p /opt/bitbucket-runner
cd /opt/bitbucket-runner
if [ ! -x /opt/bitbucket-runner/bin/start.sh ]; then
  {{download_runner}}
  tar xzf runner.tar.gz
  rm runner.tar.gz
fi
if [ ! -x /opt/bitbucket-runner/jdk/bin/java ]; then
  {{download_jdk}}
  mkdir -p jdk
  tar xzf jdk.tar.gz -C jdk --strip-components 1
  rm jdk.tar.gz
fi
{{launcher}}
echo "linux bitbucket runner v{{version}} installed"
