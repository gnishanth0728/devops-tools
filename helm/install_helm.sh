#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

case "$(dpkg --print-architecture)" in
  amd64|arm64)
    helm_arch="$(dpkg --print-architecture)"
    ;;
  *)
    printf 'Unsupported Debian package architecture: %s\n' "$(dpkg --print-architecture)" >&2
    exit 1
    ;;
esac

apt_install curl jq tar
download_dir="$(mktemp -d)"
trap 'rm -rf "$download_dir"' EXIT

curl -fsSL 'https://api.github.com/repos/helm/helm/releases?per_page=20' |
  jq -r '[.[] | select(.draft == false and .prerelease == false) | .tag_name] | .[:8][]' \
    > "$download_dir/options.txt"
mapfile -t helm_versions < "$download_dir/options.txt"

if ((${#helm_versions[@]} == 0)); then
  printf 'No stable Helm releases were found.\n' >&2
  exit 1
fi

printf 'Available Helm versions:\n'
for index in "${!helm_versions[@]}"; do
  printf '%d) %s\n' "$((index + 1))" "${helm_versions[$index]}"
done

read -r -p 'Select a version by number: ' selection
if [[ ! "$selection" =~ ^[0-9]+$ ]] || ((selection < 1 || selection > ${#helm_versions[@]})); then
  printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
  exit 2
fi

helm_version="${helm_versions[$((selection - 1))]#v}"
archive_name="helm-v${helm_version}-linux-${helm_arch}.tar.gz"
curl -fL "https://get.helm.sh/$archive_name" -o "$download_dir/$archive_name"
curl -fL "https://get.helm.sh/$archive_name.sha256sum" -o "$download_dir/$archive_name.sha256sum"
(cd "$download_dir" && sha256sum --check --status "$archive_name.sha256sum")
tar -xzf "$download_dir/$archive_name" -C "$download_dir"
sudo install -o root -g root -m 0755 "$download_dir/linux-${helm_arch}/helm" /usr/local/bin/helm
helm version --short
