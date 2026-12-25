set -eu
mkdir -p .kinhin/videos/out .kinhin/videos/.cache
set -- --project "$VIDEO_PROJECT"
[ -z "${VIDEO_THEME:-}" ] || set -- "$@" --theme "$VIDEO_THEME"
[ -z "${VIDEO_FORMAT:-}" ] || set -- "$@" --format "$VIDEO_FORMAT"
[ -z "${VIDEO_CAPTIONS:-}" ] || set -- "$@" --captions "$VIDEO_CAPTIONS"
[ -z "${VIDEO_CAPTION_STYLE:-}" ] || set -- "$@" --caption-style "$VIDEO_CAPTION_STYLE"
[ -z "${VIDEO_MUSIC:-}" ] || set -- "$@" --music "$VIDEO_MUSIC"
[ -z "${VIDEO_QUALITY:-}" ] || set -- "$@" --quality "$VIDEO_QUALITY"
[ -z "${VIDEO_FPS:-}" ] || set -- "$@" --fps "$VIDEO_FPS"
[ "${VIDEO_FAST:-false}" != "true" ] || set -- "$@" --fast
docker run --rm \
  -v "$PWD":/project:ro \
  -v "$PWD/.kinhin/videos/out":/work/out \
  -v "$PWD/.kinhin/videos/.cache":/work/raw \
  "$VIDEO_IMAGE" /work/scripts/container-build.sh "$@"
