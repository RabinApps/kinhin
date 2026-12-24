kinhin_user_home="$(kinhin_home_of {{user}})"
for kinhin_rel in .local/share/mise .local/state/mise .config/mise .rustup .cargo/bin .cargo/env .gem .local/share/gem fvm .docker/buildx/instances/kinhin .docker/contexts/meta/8dd62385d58987c973e20f07afc7d84500728e3d75bbf83ea5500387733088e3 .docker/contexts/tls/8dd62385d58987c973e20f07afc7d84500728e3d75bbf83ea5500387733088e3; do
  if [ -e "$kinhin_template_home/$kinhin_rel" ] && ! $kinhin_sudo test -e "$kinhin_user_home/$kinhin_rel"; then
    kinhin_no_symlink "$kinhin_user_home" "$kinhin_rel"
    kinhin_as {{user}} mkdir -p "$(dirname "$kinhin_user_home/$kinhin_rel")"
    kinhin_no_symlink "$kinhin_user_home" "$kinhin_rel"
    kinhin_copy_private "$kinhin_template_home/$kinhin_rel" "$kinhin_user_home/$kinhin_rel" {{user}}:"$runner_group" \
      "$kinhin_template_home" "$kinhin_user_home"
  fi
done
: "${kinhin_flutter_rev_dir:=/var/lib/kinhin/flutter-rev}"
if [ "$(uname -s)" = Linux ] && [ -x "$kinhin_flutter_sdk/bin/flutter" ]; then
  kinhin_sdk_rev="$(git -c safe.directory='*' -C "$kinhin_flutter_sdk" rev-parse HEAD 2>/dev/null || true)"
  kinhin_rev_file="$kinhin_flutter_rev_dir/{{user}}"
  kinhin_copy_rev="$($kinhin_sudo cat "$kinhin_rev_file" 2>/dev/null || true)"
  if ! $kinhin_sudo test -e "$kinhin_user_home/.kinhin-flutter" || { [ -n "$kinhin_sdk_rev" ] && [ "$kinhin_copy_rev" != "$kinhin_sdk_rev" ]; }; then
    kinhin_no_symlink "$kinhin_user_home" .kinhin-flutter
    kinhin_no_symlink "$kinhin_user_home" .kinhin-flutter.new
    kinhin_no_symlink "$kinhin_user_home" .kinhin-flutter.old
    # The new SDK is built beside the old one, so a job still using the old one keeps it until the swap.
    $kinhin_sudo rm -rf "$kinhin_user_home/.kinhin-flutter.new"
    kinhin_copy_private "$kinhin_flutter_sdk" "$kinhin_user_home/.kinhin-flutter.new" {{user}}:"$runner_group" \
      || { echo "kinhin: could not copy the Flutter SDK for {{user}}" >&2; exit 1; }
    $kinhin_sudo rm -rf "$kinhin_user_home/.kinhin-flutter.old"
    if $kinhin_sudo test -e "$kinhin_user_home/.kinhin-flutter"; then
      $kinhin_sudo mv -T "$kinhin_user_home/.kinhin-flutter" "$kinhin_user_home/.kinhin-flutter.old"
    fi
    $kinhin_sudo mv -T "$kinhin_user_home/.kinhin-flutter.new" "$kinhin_user_home/.kinhin-flutter"
    $kinhin_sudo rm -rf "$kinhin_user_home/.kinhin-flutter.old"
    # Root writes the revision into a directory no runner user can write, so no symlink can redirect it.
    if [ -n "$kinhin_sdk_rev" ]; then
      $kinhin_sudo mkdir -p "$kinhin_flutter_rev_dir"
      $kinhin_sudo sh -c 'printf "%s\n" "$1" > "$2"' sh "$kinhin_sdk_rev" "$kinhin_rev_file"
    fi
  fi
fi
