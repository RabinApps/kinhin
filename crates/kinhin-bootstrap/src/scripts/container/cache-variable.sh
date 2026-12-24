if [ -d "/var/kinhin-cache" ]; then
  export {{variable}}="/var/kinhin-cache/{{subdirectory}}"
  mkdir -p "/var/kinhin-cache/{{subdirectory}}" 2>/dev/null || true
fi
