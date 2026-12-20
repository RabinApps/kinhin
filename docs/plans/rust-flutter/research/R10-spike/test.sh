cd /w/out; mkdir -p /tmp/o; cp /w/fixture.json .
echo "== probes"; ./osprobe; ./ffiprobe /tmp/o/ffilk; ./pg
: > /tmp/o/lk
flock -x /tmp/o/lk sh -c './probeprobe /tmp/o/lk try' | sed 's/^/while flock(1) holds it: /'
./probeprobe /tmp/o/lk hold > /tmp/o/h & sleep 1; if flock -n -x /tmp/o/lk true; then echo "while dart holds it: flock GOT it"; else echo "while dart holds it: flock refused"; fi; wait
echo "== bench"; ./runner /w/out
