#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

if ! command -v java >/dev/null 2>&1; then
	printf 'Install Java first; Gradle requires a Java runtime.\n' >&2
	exit 1
fi

apt_install curl jq unzip
download_dir="$(mktemp -d)"
trap 'rm -rf "$download_dir"' EXIT

curl -fsSL https://services.gradle.org/versions/all -o "$download_dir/releases.json"
jq -r '
	[
		.[]
		| select(.final == true and .broken == false)
		| [.version, .buildTime, .downloadUrl, .checksum]
	]
	| sort_by(.[1])
	| reverse
	| .[:8][]
	| [.[0], .[2], .[3]]
	| @tsv
' "$download_dir/releases.json" > "$download_dir/options.tsv"

gradle_versions=()
gradle_urls=()
gradle_checksums=()
while IFS=$'\t' read -r version url checksum; do
	[[ -n "$version" ]] || continue
	gradle_versions+=("$version")
	gradle_urls+=("$url")
	gradle_checksums+=("$checksum")
done < "$download_dir/options.tsv"

if ((${#gradle_versions[@]} == 0)); then
	printf 'No stable Gradle releases were found.\n' >&2
	exit 1
fi

printf 'Available Gradle versions:\n'
for index in "${!gradle_versions[@]}"; do
	printf '%d) %s\n' "$((index + 1))" "${gradle_versions[$index]}"
done

read -r -p 'Select a version by number: ' selection
if [[ ! "$selection" =~ ^[0-9]+$ ]] || ((selection < 1 || selection > ${#gradle_versions[@]})); then
	printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
	exit 2
fi

selected_index=$((selection - 1))
archive_url="${gradle_urls[$selected_index]}"
archive_name="${archive_url##*/}"
checksum="${gradle_checksums[$selected_index]}"
curl -fL "$archive_url" -o "$download_dir/$archive_name"
printf '%s  %s\n' "$checksum" "$download_dir/$archive_name" |
	sha256sum --check --status
unzip -tq "$download_dir/$archive_name"

sudo install -d -m 0755 /opt/gradle
sudo unzip -q "$download_dir/$archive_name" -d /opt/gradle
sudo ln -sfn "/opt/gradle/gradle-${gradle_versions[$selected_index]}" /opt/gradle/current
sudo ln -sfn /opt/gradle/current/bin/gradle /usr/local/bin/gradle
gradle --version
