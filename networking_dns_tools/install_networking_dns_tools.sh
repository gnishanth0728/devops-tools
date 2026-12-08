#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

apt_install_selected_versions \
  dnsutils \
  iproute2 \
  iputils-ping \
  traceroute \
  mtr-tiny \
  netcat-openbsd \
  tcpdump \
  whois

printf 'DNS and network diagnostic tools installed.\n'
printf 'Commands: dig, nslookup, ip, ping, traceroute, mtr, nc, tcpdump, whois\n'
