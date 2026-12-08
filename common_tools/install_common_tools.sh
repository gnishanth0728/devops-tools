#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

apt_install_selected_versions \
  ca-certificates \
  curl \
  wget \
  gnupg \
  unzip \
  zip \
  build-essential \
  make \
  pkg-config \
  jq \
  dnsutils \
  iproute2 \
  htop \
  tmux

printf 'Ubuntu common tools installed.\n'
