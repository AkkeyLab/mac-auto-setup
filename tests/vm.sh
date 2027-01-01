#!/bin/bash
# Runs the full setup on a brand-new macOS VM and deletes the VM afterwards.
# Needs Apple Silicon and Tart (https://tart.run). See README.
#
#   tests/vm.sh                 macOS 27
#   tests/vm.sh tahoe           macOS 26
#   KEEP_VM=1 tests/vm.sh       keep the VM to look around in it
set -euo pipefail
cd "$(dirname "$0")/.."

release=${1:-golden-gate}
image="ghcr.io/cirruslabs/macos-$release-vanilla:latest" # no Homebrew, no Xcode tools
vm="mac-auto-setup-test-$$"

command -v tart >/dev/null || {
  echo "error: tart is not installed, see README.md" >&2
  exit 1
}

work=$(mktemp -d)
cleanup() {
  rm -rf "$work"
  if [ -n "${KEEP_VM:-}" ]; then
    echo "VM kept. Open it with 'tart run $vm', remove it with 'tart delete $vm'."
    return
  fi
  tart stop "$vm" >/dev/null 2>&1 || true
  tart delete "$vm" >/dev/null 2>&1 || true
}
trap cleanup EXIT

echo "==> Creating $vm from $image (the first download is tens of GB)"
tart clone "$image" "$vm"
tart run --no-graphics "$vm" >"$work/tart.log" 2>&1 &

# The images ship with the public login admin/admin.
printf '#!/bin/sh\necho admin\n' >"$work/askpass"
chmod +x "$work/askpass"
ip=$(tart ip --wait 180 "$vm")
in_vm() {
  SSH_ASKPASS="$work/askpass" SSH_ASKPASS_REQUIRE=force /usr/bin/ssh -F /dev/null \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
    -o PubkeyAuthentication=no -o ConnectTimeout=5 -o ServerAliveInterval=30 "admin@$ip" "$@"
}
tries=0
until in_vm true 2>/dev/null; do
  tries=$((tries + 1))
  [ "$tries" -lt 30 ] || {
    echo "error: cannot reach the VM over SSH" >&2
    exit 1
  }
  sleep 5
done
in_vm sw_vers

echo "==> Copying the working tree, including uncommitted changes"
git ls-files -co --exclude-standard | while IFS= read -r f; do
  [ ! -e "$f" ] || printf '%s\n' "$f"
done >"$work/files"
COPYFILE_DISABLE=1 tar -cf - -T "$work/files" |
  in_vm 'mkdir mac-auto-setup && tar -xf - -C mac-auto-setup'

echo "==> download.sh"
in_vm 'NONINTERACTIVE=1 sh mac-auto-setup/download.sh'
echo "==> setup.sh, twice"
in_vm 'mac-auto-setup/setup.sh --non-interactive && mac-auto-setup/setup.sh --non-interactive'
echo "==> verify.sh"
in_vm 'mac-auto-setup/tests/verify.sh'
echo "VM test passed on macOS $release"
