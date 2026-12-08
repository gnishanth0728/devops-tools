#!/bin/bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"

target_user="${SUDO_USER:-${USER:-}}"

if [[ -z "$target_user" || "$target_user" == "root" ]] || ! id "$target_user" >/dev/null 2>&1; then
  printf 'Run this script as a regular user, or set a valid target_user.\n' >&2
  exit 1
fi

# Remove conflicting packages
conflicting_packages=(
  docker.io docker-doc docker-compose docker-compose-v2
  docker-buildx podman-docker containerd runc
)
installed_packages=()

for package in "${conflicting_packages[@]}"; do
  if dpkg-query -W -f='${db:Status-Status}\n' "$package" 2>/dev/null |
    grep -qx 'installed'; then
    installed_packages+=("$package")
  fi
done

# Install using apt repository
# Add Docker's official GPG key:
sudo apt update
sudo apt install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

# Add the repository to Apt sources:
sudo tee /etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF

sudo apt update

# Install the Docker packages.
select_apt_version docker-ce
docker_version="$SELECTED_APT_VERSION"
if ! apt-cache madison docker-ce-cli | awk -F '|' '{gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2}' | grep -Fx "$docker_version" >/dev/null; then
  printf 'No matching Docker CLI package is available for %s.\n' "$docker_version" >&2
  exit 1
fi
if ((${#installed_packages[@]})); then
  sudo apt-get remove -y "${installed_packages[@]}"
fi
sudo apt-get install -y --allow-downgrades "docker-ce=$docker_version" "docker-ce-cli=$docker_version" containerd.io docker-buildx-plugin docker-compose-plugin

# Start Docker and enable it at boot
sudo systemctl enable --now docker
sudo systemctl is-active --quiet docker
sudo systemctl is-enabled docker

# Create the docker group
sudo groupadd --force docker

# Add your user to the docker group
sudo usermod -aG docker "$target_user"
printf 'Added %s to the docker group. Log out and back in for this to take effect.\n' "$target_user"

# Verify the Docker engine without pulling an image or contacting a registry
sudo docker version
