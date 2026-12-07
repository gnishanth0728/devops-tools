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

apt_install curl jq

download_file="$(mktemp)"
checksum_file="$(mktemp)"
releases_file="$(mktemp)"
trap 'rm -f "$download_file" "$checksum_file" "$releases_file"' EXIT

curl -fsSL 'https://api.github.com/repos/kubernetes/minikube/releases?per_page=20' |
  jq -r '[.[] | select(.draft == false and .prerelease == false) | .tag_name] | .[:8][]' \
    > "$releases_file"
mapfile -t minikube_versions < "$releases_file"

if ((${#minikube_versions[@]} == 0)); then
  printf 'No stable Minikube releases were found.\n' >&2
  exit 1
fi

printf 'Available Minikube versions:\n'
for index in "${!minikube_versions[@]}"; do
  printf '%d) %s\n' "$((index + 1))" "${minikube_versions[$index]}"
done

read -r -p 'Select a version by number: ' selection
if [[ ! "$selection" =~ ^[0-9]+$ ]] || ((selection < 1 || selection > ${#minikube_versions[@]})); then
  printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
  exit 2
fi

minikube_version="${minikube_versions[$((selection - 1))]}"
release_url="https://storage.googleapis.com/minikube/releases/${minikube_version}"

curl -fL --retry 3 \
  "$release_url/minikube-linux-${minikube_arch}" \
  -o "$download_file"
curl -fL --retry 3 "$release_url/minikube-linux-${minikube_arch}.sha256" -o "$checksum_file"
checksum="$(tr -d '[:space:]' < "$checksum_file")"
printf '%s  %s\n' "$checksum" "$download_file" | sha256sum --check --status
sudo install -o root -g root -m 0755 "$download_file" /usr/local/bin/minikube

if [[ "$install_only" == true ]]; then
  printf 'Minikube is installed. Log out and back in, then choose Minikube from the menu to start a cluster.\n'
  exit 0
fi

minikube start --driver=docker
minikube status
minikube kubectl -- get nodes
