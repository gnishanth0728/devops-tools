#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

sudo apt-get update
mapfile -t java_package_names < <(
	apt-cache pkgnames |
		awk '/^openjdk-[0-9]+-jdk$/ {print}' |
		sort -V
)

java_packages=()
java_versions=()
for package in "${java_package_names[@]}"; do
	candidate="$(apt-cache policy "$package" | awk '/Candidate:/ {print $2}')"
	if [[ -n "$candidate" && "$candidate" != '(none)' ]]; then
		java_packages+=("$package")
		java_versions+=("$candidate")
	fi
done

if ((${#java_packages[@]} == 0)); then
	printf 'No OpenJDK packages are available from the configured Ubuntu repositories.\n' >&2
	exit 1
fi

printf 'Available OpenJDK versions:\n'
for index in "${!java_packages[@]}"; do
	java_major="${java_packages[$index]#openjdk-}"
	java_major="${java_major%-jdk}"
	printf '%d) OpenJDK %s (%s)\n' "$((index + 1))" "$java_major" "${java_versions[$index]}"
done

read -r -p 'Select a version by number: ' selection
if [[ ! "$selection" =~ ^[0-9]+$ ]] || ((selection < 1 || selection > ${#java_packages[@]})); then
	printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
	exit 2
fi

selected_index=$((selection - 1))
sudo apt-get install -y "${java_packages[$selected_index]}=${java_versions[$selected_index]}"
java --version
