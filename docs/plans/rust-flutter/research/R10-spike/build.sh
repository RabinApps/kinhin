set -e
cd /w
if [ "$1" = dart ]; then
  dart compile exe dart/server.dart -o out/dart >/dev/null; dart compile exe dart/server_iso.dart -o out/dartiso >/dev/null
  for f in os ffi probe; do dart compile exe $f.dart -o out/$f"probe" >/dev/null; done
else
  cp -R rust /tmp/r && cd /tmp/r && cargo build --release --offline 2>&1 | tail -1 && cp target/release/server /w/out/rust && rustc /w/pg.rs -o /w/out/pg
fi
ls -l /w/out | awk '{print $5,$9}'
