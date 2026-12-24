{{prepare}}
if ! {{invocation}}; then
  echo {{failure}} >&2
  kinhin_as {{user}} tail -n 40 {{log}} >&2
  exit 1
fi
