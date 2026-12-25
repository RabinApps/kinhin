set -e
ssh_folder="$(eval echo ~{{user}})/.ssh"
mkdir -p "$ssh_folder"
chmod 700 "$ssh_folder"
touch "$ssh_folder/authorized_keys"
grep -qxF {{key}} "$ssh_folder/authorized_keys" || echo {{key}} >> "$ssh_folder/authorized_keys"
chmod 600 "$ssh_folder/authorized_keys"
