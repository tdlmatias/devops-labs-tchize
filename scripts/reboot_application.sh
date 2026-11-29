#!/usr/bin/env bash
# Run reboot_Application.yml while holding a controller-side lock, so two
# overlapping runs cannot stop/reboot/start the same hosts at the same time
# (which would reboot a host a second time just after its services came back).
#
# The lock is an flock(1) on a file; the kernel releases it when this script
# exits, even if it is killed, so a crashed run never leaves a stale lock.
# The lock only covers runs started on this controller through this script.
#
# Usage (from the repository root):
#   scripts/reboot_application.sh [extra ansible-playbook args...]
#
# Environment:
#   REBOOT_APP_LOCK  lock file path (default: ${TMPDIR:-/tmp}/reboot_application.lock)
#   INVENTORY        inventory path (default: inventories/hosts/hosts)
set -euo pipefail

if ! command -v flock >/dev/null 2>&1; then
  echo "error: flock(1) is required (util-linux on Linux; 'brew install flock' on macOS)" >&2
  exit 1
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
lock_file="${REBOOT_APP_LOCK:-${TMPDIR:-/tmp}/reboot_application.lock}"
inventory="${INVENTORY:-inventories/hosts/hosts}"

cd "$repo_root"

exec 9>"$lock_file"
if ! flock -n 9; then
  echo "error: another reboot_Application.yml run holds $lock_file; refusing to start" >&2
  exit 1
fi

# No `exec` here: the lock stays held by this shell (fd 9) until
# ansible-playbook finishes.
ansible-playbook -i "$inventory" reboot_Application.yml "$@"
