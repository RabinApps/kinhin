if [ -d "{{mount}}" ]; then
  export {{variable}}="{{mount}}/{{subdirectory}}"
  mkdir -p "{{mount}}/{{subdirectory}}" 2>/dev/null || true
fi