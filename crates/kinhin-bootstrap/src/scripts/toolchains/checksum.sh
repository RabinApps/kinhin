if command -v sha256sum >/dev/null 2>&1; then
  printf '%s  %s\n' '{{digest}}' "$tmp/$asset" | sha256sum -c -
else
  printf '%s  %s\n' '{{digest}}' "$tmp/$asset" | shasum -a 256 -c -
fi
