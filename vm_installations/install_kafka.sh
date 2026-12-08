#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

if [[ ! -d /run/systemd/system ]]; then
  printf 'A systemd-based Ubuntu VM is required.\n' >&2
  exit 1
fi
for command in curl python3 tar sha512sum ss; do
  if ! command -v "$command" >/dev/null 2>&1; then
    printf 'Required command not found: %s\n' "$command" >&2
    exit 1
  fi
done
if [[ ! -x /usr/bin/java ]]; then
  printf 'Install Java 17 or newer before installing Kafka.\n' >&2
  exit 1
fi
java_version="$(/usr/bin/java -version 2>&1 | awk -F '"' '/version/ {print $2}')"
java_major="${java_version%%.*}"
if [[ ! "$java_major" =~ ^[0-9]+$ ]] || ((java_major < 17)); then
  printf 'Kafka requires Java 17 or newer; detected %s.\n' "$java_version" >&2
  exit 1
fi

for path in /opt/devops-tools/kafka /etc/devops-tools-kafka /var/lib/devops-tools-kafka \
  /var/log/devops-tools-kafka /etc/systemd/system/devops-tools-kafka.service; do
  if sudo test -e "$path" || sudo test -L "$path"; then
    printf 'Existing Kafka installation or data at %s. Refusing to overwrite it.\n' "$path" >&2
    exit 1
  fi
done
if getent passwd devops-kafka >/dev/null || getent group devops-kafka >/dev/null; then
  printf 'The devops-kafka user or group already exists; refusing to reuse it.\n' >&2
  exit 1
fi
if [[ -n "$(ss -ltnH '( sport = :9092 or sport = :9093 )')" ]]; then
  printf 'TCP port 9092 or 9093 is already in use.\n' >&2
  exit 1
fi

work_dir="$(mktemp -d)"
trap 'rm -rf -- "$work_dir"' EXIT
curl --max-time 30 -fsSL https://downloads.apache.org/kafka/ -o "$work_dir/releases.html"
mapfile -t versions < <(python3 -c '
from html.parser import HTMLParser
import re
import sys

class Links(HTMLParser):
    def handle_starttag(self, tag, attrs):
        if tag == "a":
            href = dict(attrs).get("href", "")
            if re.fullmatch(r"4\.[0-9]+\.[0-9]+/", href) and int(href.split(".")[1]) >= 1:
                print(href[:-1])

parser = Links()
with open(sys.argv[1], encoding="utf-8") as source:
    parser.feed(source.read())
' "$work_dir/releases.html" | sort -Vr | awk 'NR <= 8')
if ((${#versions[@]} == 0)); then
  printf 'No supported Kafka 4.1 or later releases found.\n' >&2
  exit 1
fi
printf 'Available Apache Kafka releases:\n'
for index in "${!versions[@]}"; do
  printf '%d) %s\n' "$((index + 1))" "${versions[$index]}"
done
if ! read -r -p 'Select a version by number: ' selection ||
  [[ ! "$selection" =~ ^[1-9][0-9]*$ ]] || (( ${#selection} > 6 )) || ((selection > ${#versions[@]})); then
  printf 'Invalid version selection.\n' >&2
  exit 2
fi
version="${versions[$((selection - 1))]}"
printf 'Install Kafka %s as a local-only, single-node service? [y/N]: ' "$version"
if ! read -r confirmation || [[ ! "$confirmation" =~ ^[Yy]([Ee][Ss])?$ ]]; then
  printf 'Installation cancelled.\n'
  exit 0
fi

archive="kafka_2.13-${version}.tgz"
base_url="https://downloads.apache.org/kafka/${version}/${archive}"
curl --retry 2 --max-time 300 -fsSL "$base_url" -o "$work_dir/$archive"
curl --retry 2 --max-time 30 -fsSL "$base_url.sha512" -o "$work_dir/checksum"
checksum="$(awk -F: 'NR == 1 {print $2; next} {print}' "$work_dir/checksum" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')"
if [[ ! "$checksum" =~ ^[a-f0-9]{128}$ ]] ||
  ! printf '%s  %s\n' "$checksum" "$work_dir/$archive" | sha512sum --check --status; then
  printf 'Kafka archive checksum verification failed.\n' >&2
  exit 1
fi
tar -xzf "$work_dir/$archive" -C "$work_dir"

sudo useradd --system --user-group --no-create-home --shell /usr/sbin/nologin devops-kafka
sudo install -d -m 0755 /opt/devops-tools /etc/devops-tools-kafka
sudo mv "$work_dir/kafka_2.13-$version" /opt/devops-tools/kafka
sudo chown -R root:root /opt/devops-tools/kafka
sudo install -d -o devops-kafka -g devops-kafka -m 0750 /var/lib/devops-tools-kafka/data /var/log/devops-tools-kafka
sudo tee /etc/devops-tools-kafka/server.properties >/dev/null <<'EOF'
process.roles=broker,controller
node.id=1
controller.quorum.bootstrap.servers=localhost:9093
listeners=PLAINTEXT://127.0.0.1:9092,CONTROLLER://127.0.0.1:9093
advertised.listeners=PLAINTEXT://localhost:9092,CONTROLLER://localhost:9093
controller.listener.names=CONTROLLER
inter.broker.listener.name=PLAINTEXT
listener.security.protocol.map=CONTROLLER:PLAINTEXT,PLAINTEXT:PLAINTEXT
log.dirs=/var/lib/devops-tools-kafka/data
offsets.topic.replication.factor=1
transaction.state.log.replication.factor=1
transaction.state.log.min.isr=1
group.initial.rebalance.delay.ms=0
EOF

cluster_id="$(sudo -u devops-kafka env LOG_DIR=/var/log/devops-tools-kafka /opt/devops-tools/kafka/bin/kafka-storage.sh random-uuid)"
sudo -u devops-kafka env LOG_DIR=/var/log/devops-tools-kafka \
  /opt/devops-tools/kafka/bin/kafka-storage.sh format --standalone -t "$cluster_id" -c /etc/devops-tools-kafka/server.properties
sudo tee /etc/systemd/system/devops-tools-kafka.service >/dev/null <<'EOF'
[Unit]
Description=Apache Kafka single-node broker
After=network.target

[Service]
Type=simple
User=devops-kafka
Group=devops-kafka
Environment=LOG_DIR=/var/log/devops-tools-kafka
ExecStart=/opt/devops-tools/kafka/bin/kafka-server-start.sh /etc/devops-tools-kafka/server.properties
Restart=on-failure
RestartSec=5
TimeoutStopSec=180

[Install]
WantedBy=multi-user.target
EOF
sudo systemctl daemon-reload
sudo systemctl enable --now devops-tools-kafka
sudo systemctl is-active --quiet devops-tools-kafka
printf 'Kafka %s is running on localhost:9092.\n' "$version"
printf 'Data is stored at /var/lib/devops-tools-kafka; keep it when upgrading or recovering.\n'
