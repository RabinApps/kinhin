rm -rf repo && mkdir repo && cd repo && git init -q
line=$(head -c 400 /dev/zero | tr '\0' x)
i=0
while [ "$i" -lt __FILES__ ]; do
  d="src/m$((i % 25))"; mkdir -p "$d"
  printf 'file %s\n%s\n' "$i" "$line" > "$d/f$i.txt"
  i=$((i + 1))
done
