#!/bin/bash
# shellcheck disable=SC2154
set -euo pipefail

# detect distribution
distro=$(grep -E '^ID=' /etc/os-release | cut -d= -f2 | tr -d '"')

# install ssh server and python for ansible bootstrap
case "$distro" in
ubuntu | debian)
  usermod -aG sudo "${username}"
  apt-get update
  apt-get -y install curl git openssh-server python3
  systemctl enable --now ssh
  ;;
fedora | almalinux | rocky)
  usermod -aG wheel "${username}"
  dnf -y install curl git openssh-server python3
  systemctl enable --now sshd
  ;;
arch)
  usermod -aG wheel "${username}"
  pacman -Sy --noconfirm curl git openssh python
  systemctl enable --now sshd
  ;;
*)
  echo "Unsupported distribution: $distro"
  exit 1
  ;;
esac

echo "Setup complete for $distro at $(date '+%a %b %-d %r %Z %Y')" >/var/log/tofu-provision.log
