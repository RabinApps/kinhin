n=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)
i=0
while [ "$i" -lt "$n" ]; do gzip -c rand.bin > /dev/null & i=$((i + 1)); done
wait
echo "KINHIN_BENCH_BYTES=$((n * __MEGABYTES__ * 1048576))"
