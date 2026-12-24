  if [ "$(git -C "$kinhin_src" rev-parse HEAD)" != '{{commit}}' ]; then
    echo "error: gitea-runner v{{version}} is not at commit {{commit}}; refusing to build it" >&2
    exit 1
  fi
