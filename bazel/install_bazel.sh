#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

case "$(uname -m)" in
  x86_64)
    bazel_arch=x86_64
    ;;
  *)
    printf 'Bazel release binaries are not configured for CPU architecture %s.\n' "$(uname -m)" >&2
    exit 1
    ;;
esac

apt_install curl jq
download_dir="$(mktemp -d)"
trap 'rm -rf "$download_dir"' EXIT

curl -fsSL 'https://api.github.com/repos/bazelbuild/bazel/releases?per_page=30' |
  jq -r '[.[] | select(.draft == false and .prerelease == false) | .tag_name] | .[:8][]' \
    > "$download_dir/options.txt"
mapfile -t bazel_versions < "$download_dir/options.txt"

if ((${#bazel_versions[@]} == 0)); then
  printf 'No stable Bazel releases were found.\n' >&2
  exit 1
fi

printf 'Available Bazel versions:\n'
for index in "${!bazel_versions[@]}"; do
  printf '%d) %s\n' "$((index + 1))" "${bazel_versions[$index]}"
done

read -r -p 'Select a version by number: ' selection
if [[ ! "$selection" =~ ^[0-9]+$ ]] || ((selection < 1 || selection > ${#bazel_versions[@]})); then
  printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
  exit 2
fi

bazel_version="${bazel_versions[$((selection - 1))]}"
archive_name="bazel-${bazel_version}-linux-${bazel_arch}"
release_url="https://releases.bazel.build/${bazel_version}/release"
curl -fL "$release_url/$archive_name" -o "$download_dir/$archive_name"
curl -fL "$release_url/$archive_name.sha256" -o "$download_dir/$archive_name.sha256"
(cd "$download_dir" && sha256sum --check --status "$archive_name.sha256")
sudo install -o root -g root -m 0755 "$download_dir/$archive_name" /usr/local/bin/bazel
bazel --version
