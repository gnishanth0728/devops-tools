#!/usr/bin/env bash

require_ubuntu() {
  if [[ "$EUID" -eq 0 ]]; then
    printf 'Run this installer as a regular user, not with sudo.\n' >&2
    return 1
  fi

  if [[ ! -r /etc/os-release ]]; then
    printf 'Cannot determine the operating system.\n' >&2
    return 1
  fi

  source /etc/os-release
  if [[ "${ID:-}" != ubuntu ]]; then
    printf 'This installer supports Ubuntu.\n' >&2
    return 1
  fi

  return 0
}

apt_install() {
  sudo apt-get update
  sudo apt-get install -y "$@"
}

install_hashicorp_repository() {
  apt_install ca-certificates curl gnupg
  sudo install -d -m 0755 /usr/share/keyrings
  curl -fsSL https://apt.releases.hashicorp.com/gpg |
    gpg --dearmor |
    sudo tee /usr/share/keyrings/hashicorp-archive-keyring.gpg >/dev/null
  sudo chmod a+r /usr/share/keyrings/hashicorp-archive-keyring.gpg

  source /etc/os-release
  local codename="${VERSION_CODENAME:-${UBUNTU_CODENAME:-}}"
  if [[ -z "$codename" ]]; then
    printf 'Cannot determine the Ubuntu release codename for the HashiCorp repository.\n' >&2
    return 1
  fi

  printf 'deb [arch=%s signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com %s main\n' \
    "$(dpkg --print-architecture)" "$codename" |
    sudo tee /etc/apt/sources.list.d/hashicorp.list >/dev/null

  sudo apt-get update
}
