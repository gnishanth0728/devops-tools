#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

motd_source="$script_dir/show_system_info.sh"
motd_target=/etc/update-motd.d/90-devops-tools-info

if [[ -e "$motd_target" || -L "$motd_target" ]]; then
  if [[ ! -L "$motd_target" ]] && cmp -s "$motd_source" "$motd_target"; then
    printf 'The system information login banner is already installed.\n'
    exit 0
  fi
  printf 'Refusing to overwrite an existing MOTD script: %s\n' "$motd_target" >&2
  exit 1
fi

if ! command -v curl >/dev/null 2>&1; then
  apt_install curl
fi

sudo install -d -m 0755 /etc/update-motd.d
sudo install -o root -g root -m 0755 "$motd_source" "$motd_target"
printf 'System information login banner installed at %s.\n' "$motd_target"
printf 'It appears at the next login when PAM MOTD is enabled.\n'
