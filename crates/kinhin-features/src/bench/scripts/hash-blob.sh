if command -v shasum >/dev/null 2>&1; then shasum -a 256 blob.bin >/dev/null; else sha256sum blob.bin >/dev/null; fi
