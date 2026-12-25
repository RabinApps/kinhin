cd project
ws=$(ls -d *.xcworkspace 2>/dev/null | head -n 1 || true)
proj=$(ls -d *.xcodeproj 2>/dev/null | head -n 1 || true)
xb() { if [ -n "$ws" ]; then xcodebuild -workspace "$ws" "$@"; elif [ -n "$proj" ]; then xcodebuild -project "$proj" "$@"; else xcodebuild -destination 'generic/platform=macOS' "$@"; fi; }
scheme=$(xb -list 2>/dev/null | awk '/Schemes:/{f=1;next} f&&NF{gsub(/^ +/,""); print; exit}')
[ -n "$scheme" ] || { echo "no scheme found"; exit 77; }
__BEFORE__
xb -scheme "$scheme" -derivedDataPath ../dd build CODE_SIGNING_ALLOWED=NO -quiet 2>&1 | tail -n 20
