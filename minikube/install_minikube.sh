#!/usr/bin/env bash

set -euo pipefail

install_only=false
case "${1:-}" in
  '')
    ;;
  --install-only)
    install_only=true
    ;;
  *)
    printf 'Usage: %s [--install-only]\n' "${BASH_SOURCE[0]}" >&2
    exit 2
    ;;
esac

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

if [[ "$install_only" == false ]]; then
  if ! command -v docker >/dev/null 2>&1; then
    printf 'Docker is required. Run the Docker installer first, then log out and back in.\n' >&2
    exit 1
  fi

  if ! docker info >/dev/null 2>&1; then
    printf 'Docker is not accessible to this user. Ensure Docker is running, then log out and back in after joining the docker group.\n' >&2
    exit 1
  fi
fi

case "$(uname -m)" in
  x86_64)
    minikube_arch=amd64
    ;;
  aarch64|arm64)
    minikube_arch=arm64
    ;;
  *)
    printf 'Unsupported CPU architecture: %s\n' "$(uname -m)" >&2
    exit 1
    ;;
esac

if ! command -v curl >/dev/null 2>&1; then
  sudo apt-get update
  sudo apt-get install -y curl
fi

download_file="$(mktemp)"
trap 'rm -f "$download_file"' EXIT

curl -fL --retry 3 \
  "https://storage.googleapis.com/minikube/releases/latest/minikube-linux-${minikube_arch}" \
  -o "$download_file"
sudo install -o root -g root -m 0755 "$download_file" /usr/local/bin/minikube

if [[ "$install_only" == true ]]; then
  printf 'Minikube is installed. Log out and back in, then choose Minikube from the menu to start a cluster.\n'
  exit 0
fi

minikube start --driver=docker
minikube status
minikube kubectl -- get nodes
