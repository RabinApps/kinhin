f=$(find . -name '*.swift' -not -path './.build/*' -not -path './dd/*' | head -n 1); [ -z "$f" ] || echo '// touched by kinhin bench' >> "$f"
