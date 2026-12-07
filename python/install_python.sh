#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

sudo apt-get update
mapfile -t available_python_packages < <(
	apt-cache pkgnames |
		grep -E '^python3\.[0-9]+$' |
		sort -V
)

python_packages=()
python_venv_packages=()
python_versions=()
python_package_versions=()
for package in "${available_python_packages[@]}"; do
	candidate="$(apt-cache policy "$package" | awk '/Candidate:/ {print $2}')"
	python_venv_package="${package}-venv"
	venv_candidate="$(apt-cache policy "$python_venv_package" | awk '/Candidate:/ {print $2}')"
	if [[ -n "$candidate" && "$candidate" != '(none)' && -n "$venv_candidate" && "$venv_candidate" != '(none)' ]]; then
		python_packages+=("$package")
		python_venv_packages+=("$python_venv_package")
		python_versions+=("${package#python}")
		python_package_versions+=("$candidate")
	fi
done

if ((${#python_packages[@]} == 0)); then
	printf 'No Python interpreter with a matching venv package is available from the configured APT repositories.\n' >&2
	exit 1
fi

printf 'Available Python versions with venv support:\n'
for index in "${!python_packages[@]}"; do
	printf '%d) Python %s (%s)\n' \
		"$((index + 1))" "${python_versions[$index]}" "${python_package_versions[$index]}"
done

read -r -p 'Select a version by number: ' selection
if [[ ! "$selection" =~ ^[0-9]+$ ]] || ((selection < 1 || selection > ${#python_packages[@]})); then
	printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
	exit 2
fi

selected_index=$((selection - 1))
python_package="${python_packages[$selected_index]}"
python_venv_package="${python_venv_packages[$selected_index]}"
sudo apt-get install -y "$python_package" "$python_venv_package" python3-pip

temporary_venv="$(mktemp -d)"
trap 'rm -rf "$temporary_venv"' EXIT
"$python_package" -m venv "$temporary_venv/venv"
"$temporary_venv/venv/bin/python" -m pip --version
"$python_package" --version
printf 'Create a project environment with: %s -m venv .venv\n' "$python_package"
