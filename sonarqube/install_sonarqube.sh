#!/usr/bin/env bash

set -Eeuo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

stage='checking prerequisites'
report_failure() {
  local exit_code="$1"
  printf '\nSonarQube installation failed while %s (exit code %s).\n' "$stage" "$exit_code" >&2
  printf 'Review the error above. For service startup failures, check:\n' >&2
  printf '  sudo systemctl status sonarqube --no-pager -l\n' >&2
  printf '  sudo journalctl -u sonarqube -b --no-pager -n 100\n' >&2
  printf '  sudo tail -n 100 /var/log/sonarqube/sonar.log /var/log/sonarqube/web.log /var/log/sonarqube/es.log\n' >&2
}
trap 'report_failure "$?"' ERR

memory_kib="$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)"
if ((memory_kib < 4 * 1024 * 1024)); then
  printf 'Warning: this host reports less than 4 GiB usable RAM; SonarQube may not start or may run out of memory.\n' >&2
elif ((memory_kib < 8 * 1024 * 1024)); then
  printf 'Warning: this host reports less than 8 GiB usable RAM; production workloads may require more.\n' >&2
fi

case "$(uname -m)" in
  x86_64)
    sonar_platform=linux-x86-64
    ;;
  aarch64|arm64)
    sonar_platform=linux-aarch64
    ;;
  *)
    printf 'Unsupported CPU architecture: %s\n' "$(uname -m)" >&2
    exit 1
    ;;
esac

stage='installing download prerequisites'
apt_install curl jq unzip
download_dir="$(mktemp -d)"
trap 'rm -rf "$download_dir"' EXIT

stage='fetching the version list'
curl -fsSL 'https://api.github.com/repos/SonarSource/sonarqube/releases?per_page=30' \
  -o "$download_dir/releases.json"
jq -r '[.[] | select(.draft == false and .prerelease == false) | select(.tag_name | test("^([0-9]+\\.){3}[0-9]+$")) | .tag_name] | .[:8][]' \
  "$download_dir/releases.json" > "$download_dir/options.txt"
mapfile -t sonar_versions < "$download_dir/options.txt"

if ((${#sonar_versions[@]} == 0)); then
  printf 'No stable SonarQube releases were found.\n' >&2
  exit 1
fi

printf 'Available SonarQube versions:\n'
for index in "${!sonar_versions[@]}"; do
  printf '%d) %s\n' "$((index + 1))" "${sonar_versions[$index]}"
done

read -r -p 'Select a version by number: ' selection
if [[ ! "$selection" =~ ^[1-9][0-9]*$ ]] || ((selection > ${#sonar_versions[@]})); then
  printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
  exit 2
fi

sonar_version="${sonar_versions[$((selection - 1))]}"
sonar_archive="sonarqube-${sonar_version}.zip"
sonar_url="https://binaries.sonarsource.com/Distribution/sonarqube/$sonar_archive"
stage="downloading and verifying version $sonar_version"
curl -fL "$sonar_url" -o "$download_dir/$sonar_archive"
curl -fL "$sonar_url.sha256" -o "$download_dir/$sonar_archive.sha256"
sonar_checksum="$(tr -d '[:space:]' < "$download_dir/$sonar_archive.sha256")"
if [[ ! "$sonar_checksum" =~ ^[[:xdigit:]]{64}$ ]]; then
  printf 'SonarQube release returned an invalid SHA-256 checksum.\n' >&2
  exit 1
fi
printf '%s  %s\n' "$sonar_checksum" "$download_dir/$sonar_archive" |
  sha256sum --check --status
unzip -tq "$download_dir/$sonar_archive"

stage='installing Java 21'
apt_install openjdk-21-jre
java_path="/usr/lib/jvm/java-21-openjdk-$(dpkg --print-architecture)/bin/java"
if [[ ! -x "$java_path" ]]; then
  printf 'Java 21 runtime was not found at %s.\n' "$java_path" >&2
  exit 1
fi
java_home="${java_path%/bin/java}"

stage='configuring SonarQube and system limits'
state_dir="$HOME/.local/state/devops-tools/sonarqube"
install -d -m 0700 "$state_dir"
sysctl_file=/etc/sysctl.d/90-devops-tools-sonarqube.conf

if [[ ! -f "$state_dir/created-sysctl" ]]; then
  if [[ -e "$sysctl_file" ]]; then
    printf 'Refusing to overwrite existing SonarQube sysctl config: %s\n' "$sysctl_file" >&2
    exit 1
  fi
  printf '%s\n' "$(sysctl -n vm.max_map_count)" > "$state_dir/original-vm-max-map-count"
  printf '%s\n' "$(sysctl -n fs.file-max)" > "$state_dir/original-fs-file-max"
  vm_map_count="$(<"$state_dir/original-vm-max-map-count")"
  fs_file_max="$(<"$state_dir/original-fs-file-max")"
  if ((vm_map_count < 524288 || fs_file_max < 131072)); then
    ((vm_map_count < 524288)) && vm_map_count=524288
    ((fs_file_max < 131072)) && fs_file_max=131072
    printf 'vm.max_map_count=%s\nfs.file-max=%s\n' "$vm_map_count" "$fs_file_max" |
      sudo tee "$sysctl_file" >/dev/null
    sudo sysctl -w "vm.max_map_count=$vm_map_count" "fs.file-max=$fs_file_max"
    : > "$state_dir/created-sysctl"
    printf '%s\n' "$vm_map_count" > "$state_dir/configured-vm-max-map-count"
    printf '%s\n' "$fs_file_max" > "$state_dir/configured-fs-file-max"
  else
    rm -f "$state_dir/original-vm-max-map-count" "$state_dir/original-fs-file-max"
  fi
fi

if ! id sonarqube >/dev/null 2>&1; then
  sudo useradd --system --home-dir /var/lib/sonarqube --create-home --shell /usr/sbin/nologin sonarqube
  : > "$state_dir/created-user"
fi

sonar_config_dir=/etc/sonarqube
sonar_config="$sonar_config_dir/sonar.properties"
if [[ ! -f "$state_dir/created-config" ]]; then
  if [[ -e "$sonar_config" ]]; then
    printf 'Refusing to overwrite existing SonarQube config: %s\n' "$sonar_config" >&2
    exit 1
  fi
  sudo install -d -m 0755 "$sonar_config_dir"
  sudo tee "$sonar_config" >/dev/null <<'EOF'
sonar.path.data=/var/lib/sonarqube/data
sonar.path.logs=/var/log/sonarqube
sonar.path.temp=/var/lib/sonarqube/temp
EOF
  : > "$state_dir/created-config"
fi

sonar_base=/opt/sonarqube
sonar_version_dir="$sonar_base/sonarqube-$sonar_version"
sudo install -d -m 0755 "$sonar_base"
if [[ ! -d "$sonar_version_dir" ]]; then
  sonar_stage="$(sudo mktemp -d "$sonar_base/.staging.XXXXXX")"
  if ! sudo unzip -q "$download_dir/$sonar_archive" -d "$sonar_stage"; then
    sudo rm -rf -- "$sonar_stage"
    exit 1
  fi
  sudo mv -- "$sonar_stage/sonarqube-$sonar_version" "$sonar_version_dir"
  sudo rm -rf -- "$sonar_stage"
fi
sudo ln -sfn "$sonar_version_dir" "$sonar_base/current"
if ! grep -Fqx "$sonar_version_dir" "$state_dir/installed-versions" 2>/dev/null; then
  printf '%s\n' "$sonar_version_dir" >> "$state_dir/installed-versions"
fi
sudo ln -sfn "$sonar_config" "$sonar_base/current/conf/sonar.properties"

sudo install -d -o sonarqube -g sonarqube -m 0750 \
  /var/lib/sonarqube/data /var/lib/sonarqube/temp /var/log/sonarqube
sudo chown -R sonarqube:sonarqube "$sonar_version_dir"

service_file=/etc/systemd/system/sonarqube.service
if [[ ! -f "$state_dir/created-service" ]]; then
  if [[ -e "$service_file" ]]; then
    printf 'Refusing to overwrite existing service unit: %s\n' "$service_file" >&2
    exit 1
  fi
  sudo tee "$service_file" >/dev/null <<EOF
[Unit]
Description=SonarQube Server
After=network.target

[Service]
Type=forking
User=sonarqube
Group=sonarqube
WorkingDirectory=$sonar_base/current
Environment=JAVA_HOME=$java_home
ExecStart=$sonar_base/current/bin/$sonar_platform/sonar.sh start
ExecStop=$sonar_base/current/bin/$sonar_platform/sonar.sh stop
LimitNOFILE=131072
LimitNPROC=8192
TimeoutStartSec=300
TimeoutStopSec=120
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF
  : > "$state_dir/created-service"
else
  sudo sed -i "s|^Environment=JAVA_HOME=.*|Environment=JAVA_HOME=$java_home|" "$service_file"
fi

stage='starting the SonarQube service'
sudo systemctl daemon-reload
sudo systemctl enable sonarqube
if systemctl is-active --quiet sonarqube; then
  sudo systemctl restart sonarqube
else
  sudo systemctl start sonarqube
fi
sudo systemctl is-active --quiet sonarqube

printf 'SonarQube %s is active at http://localhost:9000\n' "$sonar_version"
printf 'This uses SonarQube’s embedded database for development/evaluation; use PostgreSQL for production.\n'
printf 'For a remote EC2 browser, allow TCP 9000 in the instance security group.\n'
