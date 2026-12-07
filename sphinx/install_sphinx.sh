#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

apt_install curl jq python3-packaging python3-venv
system_python=/usr/bin/python3
if [[ ! -x "$system_python" ]]; then
  printf 'Ubuntu system Python was not found at %s.\n' "$system_python" >&2
  exit 1
fi
download_dir="$(mktemp -d)"
trap 'rm -rf "$download_dir"' EXIT

curl -fsSL https://pypi.org/pypi/Sphinx/json -o "$download_dir/releases.json"
"$system_python" - "$download_dir/releases.json" > "$download_dir/options.tsv" <<'PY'
import json
import re
import sys
from packaging.specifiers import SpecifierSet
from packaging.version import Version

with open(sys.argv[1], encoding="utf-8") as release_file:
  metadata = json.load(release_file)

python_version = Version("%d.%d.%d" % sys.version_info[:3])
releases = []
for version, files in metadata["releases"].items():
  if not re.fullmatch(r"\d+\.\d+(?:\.\d+)?", version) or not files:
    continue
  requirements = next((item.get("requires_python") for item in files if item.get("requires_python")), "")
  try:
    if requirements and python_version not in SpecifierSet(requirements):
      continue
  except Exception:
    continue
  published = files[0].get("upload_time_iso_8601", "")
  releases.append((published, version, requirements or "any"))

for _, version, requirements in sorted(releases, reverse=True)[:8]:
  print(f"{version}\t{requirements}")
PY

sphinx_versions=()
python_requirements=()
while IFS=$'\t' read -r version python_requirement; do
  [[ -n "$version" ]] || continue
  sphinx_versions+=("$version")
  python_requirements+=("$python_requirement")
done < "$download_dir/options.tsv"

if ((${#sphinx_versions[@]} == 0)); then
  printf 'No stable Sphinx releases were found.\n' >&2
  exit 1
fi

printf 'Available Sphinx versions (Python %s):\n' "$($system_python --version | awk '{print $2}')"
for index in "${!sphinx_versions[@]}"; do
  printf '%d) Sphinx %s (Python %s)\n' \
    "$((index + 1))" "${sphinx_versions[$index]}" "${python_requirements[$index]}"
done

read -r -p 'Select a version by number: ' selection
if [[ ! "$selection" =~ ^[0-9]+$ ]] || ((selection < 1 || selection > ${#sphinx_versions[@]})); then
  printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
  exit 2
fi

sphinx_version="${sphinx_versions[$((selection - 1))]}"
install_dir="/opt/sphinx/sphinx-${sphinx_version}"
sudo install -d -m 0755 /opt/sphinx
sudo "$system_python" -m venv "$install_dir"
sudo "$install_dir/bin/python" -m pip install --disable-pip-version-check "Sphinx==$sphinx_version"
sudo ln -sfn "$install_dir" /opt/sphinx/current
sudo ln -sfn /opt/sphinx/current/bin/sphinx-build /usr/local/bin/sphinx-build
sudo ln -sfn /opt/sphinx/current/bin/sphinx-quickstart /usr/local/bin/sphinx-quickstart
sphinx-build --version
