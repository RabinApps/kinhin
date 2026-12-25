rm -rf project dd && mkdir -p project
base64 --decode <<'KINHIN_BENCH_B64' | tar -x -C project
__ARCHIVE__
KINHIN_BENCH_B64
