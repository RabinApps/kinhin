set -euo pipefail

# Disable sleep so runner VMs never stall mid-job.
sudo pmset -a disablesleep 1 || true

# Make sure Remote Login (SSH) is on.
sudo systemsetup -setremotelogin on 2>/dev/null || true

{{harden_ssh}}

echo "base image prepared"
