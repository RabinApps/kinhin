#!/bin/bash
# Lints the Rust workspace for another system than this one, to find what does not compile there before CI does.
#
#   scripts/rust/cross-clippy.sh TARGET [clippy options]    such as x86_64-pc-windows-msvc -p kinhin-core
#
# Clippy never links, but build scripts compile C and assembly (ring) and would need the other system's headers. Stand-ins
# that produce empty files take the place of its compiler and archiver. The build goes into a directory of its own, so that
# no real build picks up what they made.
set -euo pipefail

cd "$(dirname "$0")/../.."

target="${1:?usage: $0 TARGET [clippy options]}"
shift
if [[ $# -eq 0 ]]; then set -- --workspace; fi

tools="$(mktemp -d)"
trap 'rm -rf "$tools"' EXIT
printf '#!/bin/sh\nexit 0\n' >"$tools/cc"
# Archivers name the file to make in different ways: `cq lib.a a.o`, `-out:lib.lib a.o`.
cat >"$tools/ar" <<'EOF'
#!/bin/sh
for argument in "$@"; do
    case "$argument" in
        *.a | *.lib) : >"${argument#[-/][oO][uU][tT]:}" ;;
    esac
done
EOF
chmod +x "$tools/cc" "$tools/ar"

name="${target//-/_}"
export "CC_$name=$tools/cc" "AR_$name=$tools/ar"
CARGO_TARGET_DIR="$PWD/target/cross-clippy" cargo clippy --locked --all-targets --target "$target" "$@" -- -D warnings
