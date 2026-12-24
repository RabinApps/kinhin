if [ -d "/var/kinhin-cache" ] && mkdir -p "/var/kinhin-cache/{{subdirectory}}" 2>/dev/null && [ -w "/var/kinhin-cache/{{subdirectory}}" ]; then
  export {{variable}}="/var/kinhin-cache/{{subdirectory}}"
fi
