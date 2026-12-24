cat > runner.sh <<'LAUNCH'
#!/bin/bash
set -euo pipefail
JDK={{root}}/jdk
if [ -d "$JDK/Contents/Home" ]; then JDK="$JDK/Contents/Home"; fi
export JAVA_HOME="$JDK"
export PATH="$JDK/bin:$PATH"
cd {{root}}/bin
exec ./start.sh "$@"
LAUNCH
chmod +x runner.sh
