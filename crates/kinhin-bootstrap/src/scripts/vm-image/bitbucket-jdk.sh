cd "$HOME/bitbucket-runner"
if [ ! -x "$HOME/bitbucket-runner/{{java_home}}/bin/java" ]; then
  {{download}}
  mkdir -p jdk
  tar xzf jdk.tar.gz -C jdk --strip-components 1
  rm jdk.tar.gz
fi
{{launcher}}
