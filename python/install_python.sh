#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

export PYENV_ROOT="${PYENV_ROOT:-$HOME/.pyenv}"

apt_install git build-essential libssl-dev zlib1g-dev libbz2-dev libreadline-dev \
	libsqlite3-dev libffi-dev liblzma-dev libncursesw5-dev libgdbm-dev \
	libnss3-dev libxml2-dev libxmlsec1-dev xz-utils tk-dev uuid-dev curl ca-certificates

if [[ ! -x "$PYENV_ROOT/bin/pyenv" ]]; then
	if [[ -e "$PYENV_ROOT" ]]; then
		printf 'Cannot install pyenv: %s already exists but contains no pyenv executable.\n' "$PYENV_ROOT" >&2
		exit 1
	fi
	mkdir -p -- "$(dirname -- "$PYENV_ROOT")"
	git clone https://github.com/pyenv/pyenv.git "$PYENV_ROOT"
fi

pyenv_bin="$PYENV_ROOT/bin/pyenv"
export PATH="$PYENV_ROOT/bin:$PATH"

available_versions="$("$pyenv_bin" install --list)"
mapfile -t python_versions < <(
	printf '%s\n' "$available_versions" |
		awk '$1 ~ /^3\.[0-9]+\.[0-9]+$/ { print $1 }' |
		sort -Vr |
		awk -F. '!seen[$1 "." $2]++' |
		head -n 10
)

if ((${#python_versions[@]} == 0)); then
	printf 'No stable Python versions were found in pyenv.\n' >&2
	exit 1
fi

printf 'Available Python versions (latest patch per release):\n'
for index in "${!python_versions[@]}"; do
	printf '%d) Python %s\n' "$((index + 1))" "${python_versions[$index]}"
done

read -r -p 'Select a version by number: ' selection
if [[ ! "$selection" =~ ^[1-9][0-9]?$ ]] || ((selection > ${#python_versions[@]})); then
	printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
	exit 2
fi

python_version="${python_versions[$((selection - 1))]}"
if [[ ! -x "$PYENV_ROOT/versions/$python_version/bin/python" ]]; then
	"$pyenv_bin" install "$python_version"
else
	printf 'Python %s is already installed.\n' "$python_version"
fi

python_bin="$PYENV_ROOT/versions/$python_version/bin/python"
temporary_dir="$(mktemp -d)"
trap 'rm -rf "$temporary_dir"' EXIT
"$python_bin" -m venv "$temporary_dir/venv"
"$temporary_dir/venv/bin/python" -m pip --version
"$python_bin" --version
printf 'Create a virtual environment with: %q -m venv .venv\n' "$python_bin"
printf 'Ubuntu system Python and your default Python selection were not changed.\n'
