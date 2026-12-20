# R10 spike (throwaway)

Sources behind [R10](../R10-all-dart.md). Run from a scratch copy laid out as `dart/` (the two servers), `rust/`, `load/`, with `run.py` and `run_iso.py`
at the top: build with `cargo build --release`, `dart compile exe` and `go build -o load`, write a `fixture.json` (a JSON array of 200 objects), then
`python3 run_iso.py`.

Linux: cross-compile `load.go` and `runner.go` for `linux/arm64`, put them with the sources and `fixture.json` in one folder mounted at `/w`, run
`build.sh dart` in `dart:3.14.2` and `build.sh rust` (with vendored crates) in `rust:1.100-slim-bookworm`, then `test.sh` in the Rust image.
