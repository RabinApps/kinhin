curl --proto-redir '=https' --tlsv1.2 -fsSL {{url}} -o '{{file}}'
expected="$({{digest_command}} || true)"
if [ -z "$expected" ]; then
  echo "error: could not determine the published SHA-256 for {{file}}; refusing to install" >&2
  rm -f '{{file}}'
  exit 1
fi
if command -v sha256sum >/dev/null 2>&1; then
  actual="$(sha256sum '{{file}}' | cut -d' ' -f1)"
else
  actual="$(shasum -a 256 '{{file}}' | cut -d' ' -f1)"
fi
if [ "$actual" != "$expected" ]; then
  echo "error: SHA-256 mismatch for {{file}} (expected $expected, got $actual)" >&2
  rm -f '{{file}}'
  exit 1
fi
