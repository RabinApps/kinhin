$kinhin_sudo mkdir -p {{directory}}
$kinhin_sudo chown -R {{user}}:"$runner_group" {{directory}}
$kinhin_sudo chmod 0750 {{directory}}
if [ "$(uname -s)" != Linux ] && [ "$(id -u)" -ne 0 ]; then
  $kinhin_sudo chmod -N {{directory}}
  $kinhin_sudo chmod +a "user:$(id -un) allow list,search,readattr,readextattr,readsecurity" {{directory}}
fi
