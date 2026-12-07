#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

case "$(uname -m)" in
  x86_64)
    node_arch=x64
    ;;
  aarch64|arm64)
    node_arch=arm64
    ;;
  *)
    printf 'Unsupported CPU architecture: %s\n' "$(uname -m)" >&2
    exit 1
    ;;
esac

apt_install curl jq tar xz-utils

download_dir="$(mktemp -d)"
trap 'rm -rf "$download_dir"' EXIT

curl -fL https://nodejs.org/dist/index.json -o "$download_dir/index.json"
jq -r --arg platform "linux-${node_arch}" '
  [.[] | select(.files | index($platform))] as $releases
  | [
      (
        $releases
        | map(select(.lts != false))
        | group_by(.version | capture("^v(?<major>[0-9]+)").major)
        | map(max_by(.date))
        | sort_by(.date)
        | reverse
        | .[:3][]
        | "\(.version)\tLTS \(.lts)"
      )
    ]
  | .[]
' "$download_dir/index.json" > "$download_dir/options.tsv"

node_versions=()
node_channels=()
while IFS=$'\t' read -r version channel; do
  [[ -n "$version" ]] || continue
  node_versions+=("$version")
  node_channels+=("$channel")
done < "$download_dir/options.tsv"

if ((${#node_versions[@]} == 0)); then
  printf 'Could not find Node.js releases for linux-%s.\n' "$node_arch" >&2
  exit 1
fi

printf 'Available Node.js versions:\n'
for index in "${!node_versions[@]}"; do
  printf '%d) %s (%s)\n' "$((index + 1))" "${node_versions[$index]}" "${node_channels[$index]}"
done

read -r -p 'Select a version by number: ' selection
if [[ ! "$selection" =~ ^[0-9]+$ ]] || ((selection < 1 || selection > ${#node_versions[@]})); then
  printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
  exit 2
fi

node_version="${node_versions[$((selection - 1))]#v}"
archive_name="node-v${node_version}-linux-${node_arch}.tar.xz"
release_url="https://nodejs.org/dist/v${node_version}"
curl -fL "$release_url/$archive_name" -o "$download_dir/$archive_name"
curl -fL "$release_url/SHASUMS256.txt" -o "$download_dir/SHASUMS256.txt"

awk -v archive_name="$archive_name" '$2 == archive_name { print; found=1 } END { if (!found) exit 1 }' \
  "$download_dir/SHASUMS256.txt" |
  (cd "$download_dir" && sha256sum --check --status)

install_dir="/opt/nodejs/node-v${node_version}-linux-${node_arch}"
sudo install -d -m 0755 /opt/nodejs
sudo tar -xJf "$download_dir/$archive_name" -C /opt/nodejs
sudo ln -sfn "$install_dir" /opt/nodejs/current

for executable in node npm npx; do
  sudo ln -sfn "/opt/nodejs/current/bin/$executable" "/usr/local/bin/$executable"
done

node --version
npm --version
