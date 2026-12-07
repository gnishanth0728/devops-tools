#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

apt_install ca-certificates curl gnupg
sudo install -d -m 0755 /usr/share/keyrings
curl -fsSL https://baltocdn.com/helm/signing.asc |
  gpg --dearmor |
  sudo tee /usr/share/keyrings/helm.gpg >/dev/null
sudo chmod a+r /usr/share/keyrings/helm.gpg

printf 'deb [arch=%s signed-by=/usr/share/keyrings/helm.gpg] https://baltocdn.com/helm/stable/debian/ all main\n' \
  "$(dpkg --print-architecture)" |
  sudo tee /etc/apt/sources.list.d/helm-stable-debian.list >/dev/null

sudo apt-get update
sudo apt-get install -y helm
helm version --short
