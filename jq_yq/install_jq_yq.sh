#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

sudo apt-get update
select_apt_version jq
jq_version="$SELECTED_APT_VERSION"
select_apt_version yq
yq_version="$SELECTED_APT_VERSION"
sudo apt-get install -y --allow-downgrades "jq=$jq_version" "yq=$yq_version"
jq --version
yq --version
