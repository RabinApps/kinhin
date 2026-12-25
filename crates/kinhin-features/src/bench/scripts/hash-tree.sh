if command -v shasum >/dev/null 2>&1; then
  find tree -type f -exec shasum -a 256 {} + >/dev/null
else
  find tree -type f -exec sha256sum {} + >/dev/null
fi
