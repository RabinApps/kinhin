kinhin_visudo=""
if command -v visudo >/dev/null 2>&1; then
  kinhin_visudo="$(command -v visudo)"
elif [ -x /usr/sbin/visudo ]; then
  kinhin_visudo=/usr/sbin/visudo
fi
if [ -z "$kinhin_visudo" ]; then
  echo "kinhin: warning: sudo is not installed in this guest; runner_user_sudo has no effect for {{user}}" >&2
else
  $kinhin_sudo rm -f "$kinhin_template_home/.kinhin-sudoers-{{index}}"
  (umask 077; printf '%s ALL=(ALL) NOPASSWD: ALL\n' {{user}} > "$kinhin_template_home/.kinhin-sudoers-{{index}}")
  $kinhin_sudo chown 0:0 "$kinhin_template_home/.kinhin-sudoers-{{index}}"
  $kinhin_sudo chmod 0440 "$kinhin_template_home/.kinhin-sudoers-{{index}}"
  if ! $kinhin_sudo "$kinhin_visudo" -cf "$kinhin_template_home/.kinhin-sudoers-{{index}}" >/dev/null; then
    $kinhin_sudo rm -f "$kinhin_template_home/.kinhin-sudoers-{{index}}"
    echo "kinhin: the sudoers entry for {{user}} failed visudo -c" >&2
    exit 1
  fi
  $kinhin_sudo mkdir -p /etc/sudoers.d
  $kinhin_sudo mv -f "$kinhin_template_home/.kinhin-sudoers-{{index}}" /etc/sudoers.d/{{user}}
fi
