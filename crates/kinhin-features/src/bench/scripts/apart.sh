f=$(mktemp "${TMPDIR:-/tmp}/kinhin-bench.XXXXXX") || exit 1
base64 --decode > "$f" <<'KINHIN_BENCH_PAYLOAD'
__PAYLOAD__
KINHIN_BENCH_PAYLOAD
bash "$f" </dev/null
rc=$?
rm -f "$f"
exit $rc
