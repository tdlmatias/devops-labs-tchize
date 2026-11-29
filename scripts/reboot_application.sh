#!/usr/bin/env bash
# Run reboot_Application.yml while holding a controller-side lock, so two
# overlapping runs cannot stop/reboot/start the same hosts at the same time
# (which would reboot a host a second time just after its services came back).
#
# The lock is an flock(1) on a fixed file inside this repository,
# .reboot_application.lock. It does not depend on TMPDIR or any other
# per-user setting, so every run from this checkout uses the same lock. The
# checkout also holds the per-VM SSH keys under .vagrant/, so runs against
# these VMs come from this checkout. The kernel releases the lock when this
# script exits, even if it is killed, so a crashed run never leaves a stale
# lock.
#
# The lock file is opened for append (never truncated) and refused if it is a
# symlink, so a planted symlink cannot be used to overwrite another file.
#
# Usage (from anywhere):
#   scripts/reboot_application.sh [extra ansible-playbook args...]
#
# Recovery after an interrupted run (only start the services, no reboot):
#   scripts/reboot_application.sh -e reboot_app_start_only=true
#
# Environment:
#   INVENTORY  inventory path (default: inventories/hosts/hosts)
set -euo pipefail

if ! command -v flock >/dev/null 2>&1; then
  echo "error: flock(1) is required (util-linux on Linux; 'brew install flock' on macOS)" >&2
  exit 1
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
lock_file="$repo_root/.reboot_application.lock"
inventory="${INVENTORY:-inventories/hosts/hosts}"

cd "$repo_root"

if [ -L "$lock_file" ]; then
  echo "error: $lock_file is a symlink; refusing to use it as a lock" >&2
  exit 1
fi

exec 9>>"$lock_file"
if ! flock -n 9; then
  echo "error: another reboot_Application.yml run holds $lock_file; refusing to start" >&2
  exit 1
fi

# No `exec` here: the lock stays held by this shell (fd 9) until
# ansible-playbook finishes.
ansible-playbook -i "$inventory" reboot_Application.yml "$@"
