cd xcodepkg
__BEFORE__
xcodebuild -scheme BenchLib -destination 'generic/platform=macOS' -derivedDataPath ../dd build CODE_SIGNING_ALLOWED=NO -quiet 2>&1 | tail -n 20
