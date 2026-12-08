#!/usr/bin/env bash

require_ubuntu() {
  if [[ "$EUID" -eq 0 ]]; then
    printf 'Run this installer as a regular user, not with sudo.\n' >&2
    return 1
  fi

  if [[ ! -r /etc/os-release ]]; then
    printf 'Cannot determine the operating system.\n' >&2
    return 1
  fi

  source /etc/os-release
  if [[ "${ID:-}" != ubuntu ]]; then
    printf 'This installer supports Ubuntu.\n' >&2
    return 1
  fi

  return 0
}

apt_install() {
  sudo apt-get update
  sudo apt-get install -y "$@"
}

select_apt_version() {
  local package="$1"
  local version_list selection index
  local -a versions=()

  version_list="$(apt-cache madison "$package")" || return 1
  mapfile -t versions < <(
    printf '%s\n' "$version_list" |
      awk -F '|' 'NF >= 2 {gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); if ($2 != "") print $2}' |
      sort -Vr -u
  )

  if ((${#versions[@]} == 0)); then
    printf 'No versions of %s are available from the configured APT repositories.\n' "$package" >&2
    return 1
  fi

  printf 'Available %s package versions:\n' "$package"
  for index in "${!versions[@]}"; do
    printf '%d) %s\n' "$((index + 1))" "${versions[$index]}"
  done
  if ! read -r -p 'Select a version by number: ' selection; then
    printf '\nNo version selected.\n' >&2
    return 1
  fi
  if [[ ! "$selection" =~ ^[1-9][0-9]*$ ]] || (( ${#selection} > 6 )) || ((selection > ${#versions[@]})); then
    printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
    return 2
  fi
  SELECTED_APT_VERSION="${versions[$((selection - 1))]}"
}

install_selected_apt_package() {
  local package="$1"
  select_apt_version "$package" || return $?
  sudo apt-get install -y --allow-downgrades "$package=$SELECTED_APT_VERSION"
}

apt_install_selected_versions() {
  local package
  local -a selected_packages=()

  sudo apt-get update
  printf 'Choose an APT version for each package. Older versions can be downgrades.\n'
  for package in "$@"; do
    select_apt_version "$package" || return $?
    selected_packages+=("$package=$SELECTED_APT_VERSION")
  done
  sudo apt-get install -y --allow-downgrades "${selected_packages[@]}"
}

select_github_version() {
  local repository="$1" kind="$2" name="$3"
  local metadata selection index
  local -a versions=()

  metadata="$(curl -fsSL "https://api.github.com/repos/$repository/$kind?per_page=50")" || return 1
  case "$kind" in
    releases)
      mapfile -t versions < <(printf '%s\n' "$metadata" | jq -r '[.[] | select(.draft == false and .prerelease == false) | .tag_name | select(test("^v?[0-9]+\\.[0-9]+\\.[0-9]+$"))] | .[:8][]')
      ;;
    tags)
      mapfile -t versions < <(printf '%s\n' "$metadata" | jq -r '[.[].name | select(test("^2\\.[0-9]+\\.[0-9]+$"))] | .[:8][]')
      ;;
    *) printf 'Unsupported release source: %s\n' "$kind" >&2; return 1 ;;
  esac
  if ((${#versions[@]} == 0)); then
    printf 'No stable %s versions were found.\n' "$name" >&2
    return 1
  fi
  printf 'Available %s versions:\n' "$name"
  for index in "${!versions[@]}"; do
    printf '%d) %s\n' "$((index + 1))" "${versions[$index]}"
  done
  if ! read -r -p 'Select a version by number: ' selection; then
    printf '\nNo version selected.\n' >&2
    return 1
  fi
  if [[ ! "$selection" =~ ^[1-9][0-9]*$ ]] || (( ${#selection} > 6 )) || ((selection > ${#versions[@]})); then
    printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
    return 2
  fi
  SELECTED_RELEASE="${versions[$((selection - 1))]}"
}

install_hashicorp_repository() {
  apt_install ca-certificates curl gnupg
  sudo install -d -m 0755 /usr/share/keyrings
  curl -fsSL https://apt.releases.hashicorp.com/gpg |
    gpg --dearmor |
    sudo tee /usr/share/keyrings/hashicorp-archive-keyring.gpg >/dev/null
  sudo chmod a+r /usr/share/keyrings/hashicorp-archive-keyring.gpg

  source /etc/os-release
  local codename="${VERSION_CODENAME:-${UBUNTU_CODENAME:-}}"
  if [[ -z "$codename" ]]; then
    printf 'Cannot determine the Ubuntu release codename for the HashiCorp repository.\n' >&2
    return 1
  fi

  printf 'deb [arch=%s signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com %s main\n' \
    "$(dpkg --print-architecture)" "$codename" |
    sudo tee /etc/apt/sources.list.d/hashicorp.list >/dev/null

  sudo apt-get update
}
