#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

case "$(uname -m)" in
  x86_64) posh_arch=amd64 ;;
  aarch64|arm64) posh_arch=arm64 ;;
  *) printf 'Unsupported Oh My Posh architecture: %s\n' "$(uname -m)" >&2; exit 1 ;;
esac

state_dir="$HOME/.local/state/devops-tools/terminal-theme"
posh_dir="$HOME/.local/share/devops-tools/oh-my-posh"
if [[ -e "$posh_dir" && ! -f "$state_dir/created-oh-my-posh" ]]; then
  printf 'Refusing to overwrite an unmanaged Oh My Posh directory: %s\n' "$posh_dir" >&2
  exit 1
fi
if [[ -x "$posh_dir/oh-my-posh" && -f "$posh_dir/kali.omp.json" ]]; then
  printf 'Using the existing managed Oh My Posh installation at %s.\n' "$posh_dir"
  exit 0
fi

version=v33.4.2
asset="posh-linux-${posh_arch}"
release_url="https://github.com/JanDeDobbeleer/oh-my-posh/releases/download/$version"
download_dir="$(mktemp -d)"
trap 'rm -rf -- "$download_dir"' EXIT

curl -fL --retry 3 "$release_url/$asset" -o "$download_dir/$asset"
curl -fL --retry 3 "$release_url/checksums.txt" -o "$download_dir/checksums.txt"
awk -v asset="$asset" '$2 == asset {print; found=1} END {if (!found) exit 1}' \
  "$download_dir/checksums.txt" | (cd "$download_dir" && sha256sum --check --status)
curl -fL --retry 3 \
  "https://raw.githubusercontent.com/JanDeDobbeleer/oh-my-posh/$version/themes/kali.omp.json" \
  -o "$download_dir/kali.omp.json"
jq -e . "$download_dir/kali.omp.json" >/dev/null
chmod 0755 "$download_dir/$asset"
"$download_dir/$asset" init zsh --config "$download_dir/kali.omp.json" >/dev/null

install -d -m 0700 "$state_dir"
install -d -m 0755 "$posh_dir"
: > "$state_dir/created-oh-my-posh"
if [[ ! -x "$posh_dir/oh-my-posh" ]]; then
  install -m 0755 "$download_dir/$asset" "$posh_dir/oh-my-posh"
fi
if [[ ! -f "$posh_dir/kali.omp.json" ]]; then
  install -m 0644 "$download_dir/kali.omp.json" "$posh_dir/kali.omp.json"
fi
printf 'Oh My Posh %s and the Kali theme are available at %s.\n' "$version" "$posh_dir"
