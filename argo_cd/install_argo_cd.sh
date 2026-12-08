#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

case "$(uname -m)" in
  x86_64) argo_arch=amd64 ;;
  aarch64|arm64) argo_arch=arm64 ;;
  *) printf 'Unsupported CPU architecture: %s\n' "$(uname -m)" >&2; exit 1 ;;
esac

apt_install ca-certificates curl git

release_tags="$(git ls-remote --tags --refs https://github.com/argoproj/argo-cd.git 'refs/tags/v*')"
mapfile -t versions < <(
  printf '%s\n' "$release_tags" |
    awk '{sub("refs/tags/", "", $2); if ($2 ~ /^v[0-9]+\.[0-9]+\.[0-9]+$/) print $2}' |
    sort -Vr -u |
    awk 'NR <= 8'
)

if ((${#versions[@]} == 0)); then
  printf 'No stable Argo CD versions were found.\n' >&2
  exit 1
fi

printf 'Available Argo CD CLI versions:\n'
for index in "${!versions[@]}"; do
  printf '%d) %s\n' "$((index + 1))" "${versions[$index]}"
done

if ! read -r -p 'Select a version by number: ' selection; then
  printf '\nNo version selected.\n' >&2
  exit 1
fi
if [[ ! "$selection" =~ ^[1-9][0-9]*$ ]] || (( ${#selection} > 6 )) || ((selection > ${#versions[@]})); then
  printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
  exit 2
fi

version="${versions[$((selection - 1))]}"
asset="argocd-linux-${argo_arch}"
release_url="https://github.com/argoproj/argo-cd/releases/download/$version"
download_dir="$(mktemp -d)"
trap 'rm -rf -- "$download_dir"' EXIT

curl -fL "$release_url/$asset" -o "$download_dir/$asset"
curl -fL "$release_url/cli_checksums.txt" -o "$download_dir/cli_checksums.txt"
awk -v asset="$asset" '$2 == asset {print; found=1} END {if (!found) exit 1}' \
  "$download_dir/cli_checksums.txt" | (cd "$download_dir" && sha256sum --check --status)

sudo install -o root -g root -m 0755 "$download_dir/$asset" /usr/local/bin/argocd
/usr/local/bin/argocd version --client
printf 'Installed the Argo CD CLI only; no Kubernetes resources were changed.\n'
