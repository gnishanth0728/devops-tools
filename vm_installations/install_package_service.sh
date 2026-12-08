#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

case "${1:-}" in
  postgresql)
    package=postgresql
    service=postgresql
    data_dir=/var/lib/postgresql
    ;;
  mysql)
    package=mysql-server
    service=mysql
    data_dir=/var/lib/mysql
    ;;
  rabbitmq)
    package=rabbitmq-server
    service=rabbitmq-server
    data_dir=/var/lib/rabbitmq
    ;;
  *) printf 'Usage: bash %s {postgresql|mysql|rabbitmq}\n' "$0" >&2; exit 2 ;;
esac

if [[ ! -d /run/systemd/system ]]; then
  printf 'A systemd-based Ubuntu VM is required.\n' >&2
  exit 1
fi

if sudo test -e "$data_dir" || sudo test -L "$data_dir" ||
  [[ "$(dpkg-query -W -f='${db:Status-Status}' "$package" 2>/dev/null || true)" == installed ]]; then
  printf 'Existing %s data or package detected. Refusing to replace it.\n' "$service" >&2
  exit 1
fi

sudo apt-get update
printf 'Select a version from your configured Ubuntu APT repositories.\n'
select_apt_version "$package"
printf 'Install %s package version %s and start %s? [y/N]: ' "$package" "$SELECTED_APT_VERSION" "$service"
if ! read -r confirmation || [[ ! "$confirmation" =~ ^[Yy]([Ee][Ss])?$ ]]; then
  printf 'Installation cancelled.\n'
  exit 0
fi

sudo apt-get install -y "$package=$SELECTED_APT_VERSION"
sudo systemctl enable --now "$service"
sudo systemctl is-active --quiet "$service"
printf '%s package %s is installed and active.\n' "$service" "$SELECTED_APT_VERSION"
printf 'Review service authentication, firewall rules, backups, and updates before use.\n'
