#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

case "$(dpkg --print-architecture)" in
	amd64|arm64)
		go_arch="$(dpkg --print-architecture)"
		;;
	*)
		printf 'Unsupported Debian package architecture: %s\n' "$(dpkg --print-architecture)" >&2
		exit 1
		;;
esac

apt_install curl jq
download_dir="$(mktemp -d)"
trap 'rm -rf "$download_dir"' EXIT

curl -fsSL 'https://go.dev/dl/?mode=json&include=all' -o "$download_dir/releases.json"
jq -r --arg arch "$go_arch" '
	[
		.[]
		| select(.stable == true) as $release
		| $release.files[]
		| select(.os == "linux" and .arch == $arch and .kind == "archive")
		| [$release.version, .filename, .sha256]
	]
	| .[:6][]
	| @tsv
' "$download_dir/releases.json" > "$download_dir/options.tsv"

go_versions=()
go_archives=()
go_checksums=()
while IFS=$'\t' read -r version archive checksum; do
	[[ -n "$version" ]] || continue
	go_versions+=("$version")
	go_archives+=("$archive")
	go_checksums+=("$checksum")
done < "$download_dir/options.tsv"

if ((${#go_versions[@]} == 0)); then
	printf 'No stable Go releases found for linux-%s.\n' "$go_arch" >&2
	exit 1
fi

printf 'Available Go versions:\n'
for index in "${!go_versions[@]}"; do
	printf '%d) %s\n' "$((index + 1))" "${go_versions[$index]}"
done

read -r -p 'Select a version by number: ' selection
if [[ ! "$selection" =~ ^[0-9]+$ ]] || ((selection < 1 || selection > ${#go_versions[@]})); then
	printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
	exit 2
fi

selected_index=$((selection - 1))
archive="${go_archives[$selected_index]}"
checksum="${go_checksums[$selected_index]}"
curl -fL "https://go.dev/dl/$archive" -o "$download_dir/$archive"
printf '%s  %s\n' "$checksum" "$download_dir/$archive" |
	sha256sum --check --status

sudo rm -rf /usr/local/go
sudo tar -C /usr/local -xzf "$download_dir/$archive"
sudo ln -sfn /usr/local/go/bin/go /usr/local/bin/go
sudo ln -sfn /usr/local/go/bin/gofmt /usr/local/bin/gofmt
go version
