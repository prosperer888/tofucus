#!/usr/bin/env bash
set -euo pipefail

# Wait until cloud-init finishes its setup.
cloud-init status --wait

# install fuse-overlayfs if any instances enable nesting.
# useful for docker inside incus. (not yet try if using btrfs or zfs require fuse-overlayfs)
# E.G. For docker, '"storage-driver": "fuse-overlayfs"' inside '/etc/docker/daemon.json'
if command -v apt-get >/dev/null 2>&1; then
  apt-get update
  apt-get install -y fuse-overlayfs

elif command -v dnf >/dev/null 2>&1; then
  dnf install -y fuse-overlayfs

elif command -v pacman >/dev/null 2>&1; then
  pacman -Sy --noconfirm fuse-overlayfs

else
  echo "Cannot install fuse-overlayfs: unsupported package manager."
  exit 1
fi

echo "fuse-overlayfs installation completed."
