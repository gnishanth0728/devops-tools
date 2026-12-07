#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

if ! command -v java >/dev/null 2>&1; then
	printf 'Install Java first; Ant requires a Java runtime.\n' >&2
	exit 1
fi

apt_install curl tar
download_dir="$(mktemp -d)"
trap 'rm -rf "$download_dir"' EXIT

curl -fsSL https://archive.apache.org/dist/ant/binaries/ -o "$download_dir/index.html"
mapfile -t ant_archives < <(
	grep -oE 'apache-ant-[0-9]+\.[0-9]+\.[0-9]+-bin\.tar\.gz' "$download_dir/index.html" |
		sort -Vu |
		tail -n 8 |
		sort -Vr
)

if ((${#ant_archives[@]} == 0)); then
	printf 'No Apache Ant binary releases were found.\n' >&2
	exit 1
fi

printf 'Available Ant versions:\n'
for index in "${!ant_archives[@]}"; do
	version="${ant_archives[$index]#apache-ant-}"
	version="${version%-bin.tar.gz}"
	printf '%d) %s\n' "$((index + 1))" "$version"
done

read -r -p 'Select a version by number: ' selection
if [[ ! "$selection" =~ ^[0-9]+$ ]] || ((selection < 1 || selection > ${#ant_archives[@]})); then
	printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
	exit 2
fi

archive_name="${ant_archives[$((selection - 1))]}"
archive_url="https://archive.apache.org/dist/ant/binaries/$archive_name"
curl -fL "$archive_url" -o "$download_dir/$archive_name"
curl -fL "$archive_url.sha512" -o "$download_dir/$archive_name.sha512"
checksum="$(tr -d '[:space:]' < "$download_dir/$archive_name.sha512")"
printf '%s  %s\n' "$checksum" "$download_dir/$archive_name" |
	sha512sum --check --status

sudo install -d -m 0755 /opt/ant
sudo tar -xzf "$download_dir/$archive_name" -C /opt/ant
ant_version="${archive_name#apache-ant-}"
ant_version="${ant_version%-bin.tar.gz}"
sudo ln -sfn "/opt/ant/apache-ant-$ant_version" /opt/ant/current
sudo ln -sfn /opt/ant/current/bin/ant /usr/local/bin/ant
ant -version
