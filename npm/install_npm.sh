#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

if ! command -v node >/dev/null 2>&1 || ! command -v npm >/dev/null 2>&1; then
  printf 'Install Node.js first, then choose an npm version.\n' >&2
  exit 1
fi

apt_install curl jq
download_file="$(mktemp)"
options_file="$(mktemp)"
trap 'rm -f "$download_file" "$options_file"' EXIT

curl -fsSL https://registry.npmjs.org/npm -o "$download_file"
jq -r '
  . as $metadata
  | [
      $metadata.versions
      | keys[]
      | select(test("^[0-9]+\\.[0-9]+\\.[0-9]+$")) as $version
      | {
          version: $version,
          published: $metadata.time[$version],
          node: $metadata.versions[$version].engines.node
        }
    ]
  | sort_by(.published)
  | reverse
  | .[:8][]
  | [.version, (.node // "unspecified")]
  | @tsv
' "$download_file" > "$options_file"

npm_versions=()
node_requirements=()
while IFS=$'\t' read -r version node_requirement; do
  [[ -n "$version" ]] || continue
  npm_versions+=("$version")
  node_requirements+=("$node_requirement")
done < "$options_file"

if ((${#npm_versions[@]} == 0)); then
  printf 'No stable npm releases were found.\n' >&2
  exit 1
fi

printf 'Available npm versions (current Node.js: %s):\n' "$(node --version)"
for index in "${!npm_versions[@]}"; do
  printf '%d) npm %s (Node.js %s)\n' \
    "$((index + 1))" "${npm_versions[$index]}" "${node_requirements[$index]}"
done

read -r -p 'Select a version by number: ' selection
if [[ ! "$selection" =~ ^[0-9]+$ ]] || ((selection < 1 || selection > ${#npm_versions[@]})); then
  printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
  exit 2
fi

npm_version="${npm_versions[$((selection - 1))]}"
sudo npm install --global --engine-strict "npm@$npm_version"
npm --version
