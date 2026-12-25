# runners_per_vm: no runner user may become the guest's admin user with a known password.
kinhin_admin="$(id -un)"
if ! sudo -n sh -c {{replace_password}} sh "$kinhin_admin"; then
  echo "kinhin: could not replace the password of $kinhin_admin; refusing to share this guest between runners" >&2
  exit 1
fi
