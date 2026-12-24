exec "$1" start --name "$2" --tags "$3"{{lifetime}} \
  --build-path "$PWD/builds" --plugins-path "$PWD/plugins"
