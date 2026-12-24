if ! npm ls -g --depth=0 {{package}} >/dev/null 2>&1; then
  {{sudo}}npm install -g {{package}}
fi
