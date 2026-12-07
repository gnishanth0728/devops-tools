#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

case "$(uname -m)" in
  x86_64)
    aws_arch=x86_64
    ;;
  aarch64|arm64)
    aws_arch=aarch64
    ;;
  *)
    printf 'Unsupported CPU architecture: %s\n' "$(uname -m)" >&2
    exit 1
    ;;
esac

apt_install curl unzip

download_dir="$(mktemp -d)"
trap 'rm -rf "$download_dir"' EXIT

curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-${aws_arch}.zip" \
  -o "$download_dir/awscliv2.zip"
unzip -q "$download_dir/awscliv2.zip" -d "$download_dir"

if [[ -x /usr/local/aws-cli/v2/current/bin/aws ]]; then
  sudo "$download_dir/aws/install" --update
else
  sudo "$download_dir/aws/install"
fi

aws --version
