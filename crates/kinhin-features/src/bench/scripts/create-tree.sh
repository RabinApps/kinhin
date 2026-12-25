rm -rf tree base.bin && mkdir -p tree
head -c 1048576 /dev/urandom > base.bin
i=0
while [ "$i" -lt __FILES__ ]; do
  d="tree/d$((i % 16))"; mkdir -p "$d"
  cat base.bin base.bin base.bin base.bin > "$d/f$i.bin"
  i=$((i + 1))
done
