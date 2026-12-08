#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

case "$(uname -m)" in
  x86_64)
    eksctl_arch=amd64
    ;;
  aarch64|arm64)
    eksctl_arch=arm64
    ;;
  *)
    printf 'Unsupported CPU architecture: %s\n' "$(uname -m)" >&2
    exit 1
    ;;
esac

apt_install curl jq tar
select_github_version eksctl-io/eksctl releases eksctl
eksctl_version="$SELECTED_RELEASE"

download_dir="$(mktemp -d)"
trap 'rm -rf "$download_dir"' EXIT

asset_name="eksctl_Linux_${eksctl_arch}.tar.gz"
release_url="https://github.com/eksctl-io/eksctl/releases/download/$eksctl_version"
curl -fL "$release_url/$asset_name" -o "$download_dir/$asset_name"
curl -fL "$release_url/eksctl_checksums.txt" -o "$download_dir/checksums.txt"

awk -v asset_name="$asset_name" '$2 == asset_name { print; found=1 } END { if (!found) exit 1 }' \
  "$download_dir/checksums.txt" |
  (cd "$download_dir" && sha256sum --check --status)

tar -xzf "$download_dir/$asset_name" -C "$download_dir"
sudo install -o root -g root -m 0755 "$download_dir/eksctl" /usr/local/bin/eksctl
eksctl version
