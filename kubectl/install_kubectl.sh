#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

case "$(dpkg --print-architecture)" in
  amd64|arm64)
    kubectl_arch="$(dpkg --print-architecture)"
    ;;
  *)
    printf 'Unsupported Debian package architecture: %s\n' "$(dpkg --print-architecture)" >&2
    exit 1
    ;;
esac

apt_install ca-certificates curl jq
select_github_version kubernetes/kubernetes releases kubectl
kubectl_version="$SELECTED_RELEASE"
download_dir="$(mktemp -d)"
trap 'rm -rf "$download_dir"' EXIT

kubectl_url="https://dl.k8s.io/release/${kubectl_version}/bin/linux/${kubectl_arch}/kubectl"
curl -fsSL "$kubectl_url" -o "$download_dir/kubectl"
curl -fsSL "${kubectl_url}.sha256" -o "$download_dir/kubectl.sha256"
checksum="$(tr -d '[:space:]' < "$download_dir/kubectl.sha256")"
printf '%s  %s\n' "$checksum" "$download_dir/kubectl" |
  sha256sum --check --status

sudo install -o root -g root -m 0755 "$download_dir/kubectl" /usr/local/bin/kubectl
kubectl version --client
