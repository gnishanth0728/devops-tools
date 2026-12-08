#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

state_dir="$HOME/.local/state/devops-tools/jenkins"
install -d -m 0700 "$state_dir"

sudo apt-get update
sudo apt-get install -y ca-certificates curl fontconfig openjdk-21-jre

repo_file=/etc/apt/sources.list.d/devops-tools-jenkins.list
key_file=/usr/share/keyrings/devops-tools-jenkins.asc
if [[ ! -f "$repo_file" ]]; then
  if [[ -e "$key_file" ]]; then
    printf 'Refusing to overwrite an existing Jenkins key at %s.\n' "$key_file" >&2
    exit 1
  fi
  sudo install -d -m 0755 /usr/share/keyrings
  sudo curl -fsSL https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key -o "$key_file"
  sudo chmod a+r "$key_file"
  printf 'deb [signed-by=%s] https://pkg.jenkins.io/debian-stable binary/\n' "$key_file" |
    sudo tee "$repo_file" >/dev/null
  : > "$state_dir/created-repository"
fi

sudo apt-get update
mapfile -t jenkins_versions < <(
  apt-cache madison jenkins |
    awk -F '|' '{ gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2 }' |
    sort -Vr |
    awk '!seen[$0]++' |
    head -n 8
)

if ((${#jenkins_versions[@]} == 0)); then
  printf 'No Jenkins versions are available from the configured LTS repository.\n' >&2
  exit 1
fi

printf 'Available Jenkins LTS versions:\n'
for index in "${!jenkins_versions[@]}"; do
  printf '%d) %s\n' "$((index + 1))" "${jenkins_versions[$index]}"
done

read -r -p 'Select a version by number: ' selection
if [[ ! "$selection" =~ ^[0-9]+$ ]] || ((selection < 1 || selection > ${#jenkins_versions[@]})); then
  printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
  exit 2
fi

jenkins_version="${jenkins_versions[$((selection - 1))]}"
sudo apt-get install -y --allow-downgrades "jenkins=$jenkins_version"
sudo systemctl daemon-reload
sudo systemctl enable --now jenkins
sudo systemctl is-active --quiet jenkins

printf 'Jenkins %s is active at http://localhost:8080\n' "$jenkins_version"
printf 'Initial setup password: sudo cat /var/lib/jenkins/secrets/initialAdminPassword\n'
printf 'For a remote EC2 browser, allow TCP 8080 in the instance security group.\n'
