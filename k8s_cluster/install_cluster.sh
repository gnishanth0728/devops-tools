#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
source "$script_dir/cluster_common.sh"
require_ubuntu

printf 'Kubeadm cluster setup for Ubuntu EC2\n'
printf '1) Control plane\n2) Worker\nq) Cancel\n'
if ! read -r -p 'Select this host role: ' role_choice; then
  printf '\nNo role selected.\n' >&2
  exit 1
fi
case "$role_choice" in
  1) role=control-plane ;;
  2) role=worker ;;
  q|Q) printf 'Cluster setup cancelled.\n'; exit 0 ;;
  *) printf 'Invalid role. Choose 1, 2, or q.\n' >&2; exit 2 ;;
esac

printf '\nKubernetes versions tested with Calico 3.33:\n'
printf '1) 1.37\n2) 1.36\n3) 1.35\n'
if ! read -r -p 'Select a Kubernetes minor version: ' version_choice; then
  printf '\nNo version selected.\n' >&2
  exit 1
fi
case "$version_choice" in
  1) kubernetes_minor=1.37 ;;
  2) kubernetes_minor=1.36 ;;
  3) kubernetes_minor=1.35 ;;
  *) printf 'Invalid version. Choose 1, 2, or 3.\n' >&2; exit 2 ;;
esac

if ! command -v python3 >/dev/null 2>&1; then
  printf 'python3 is required to validate the cluster network and worker join command.\n' >&2
  exit 1
fi

if [[ "$role" == control-plane ]]; then
  if ! command -v ip >/dev/null 2>&1; then
    printf 'iproute2 is required to validate the cluster network.\n' >&2
    exit 1
  fi
  printf '\nEnter the VPC CIDR and choose pod/service CIDRs that do not overlap any VPC, peer, or on-premises network.\n'
  read -r -p 'AWS VPC IPv4 CIDR (for example 172.31.0.0/16): ' vpc_cidr
  read -r -p 'Pod IPv4 CIDR [10.244.0.0/16]: ' pod_cidr
  read -r -p 'Service IPv4 CIDR [10.96.0.0/12]: ' service_cidr
  pod_cidr="${pod_cidr:-10.244.0.0/16}"
  service_cidr="${service_cidr:-10.96.0.0/12}"
  validate_cluster_cidrs "$vpc_cidr" "$pod_cidr" "$service_cidr"

  default_ip="$(ip -4 route get 169.254.169.254 2>/dev/null | awk '{for (field=1; field<=NF; field++) if ($field == "src") {print $(field+1); exit}}' || true)"
  read -r -p "Control-plane private IPv4 address [${default_ip:-required}]: " node_ip
  node_ip="${node_ip:-$default_ip}"
  if ! python3 - "$node_ip" "$vpc_cidr" <<'PY'
import ipaddress
import sys

try:
    address = ipaddress.ip_address(sys.argv[1])
    network = ipaddress.ip_network(sys.argv[2], strict=True)
    if address.version != 4 or address not in network:
        raise ValueError("address must belong to the supplied VPC IPv4 CIDR")
except ValueError as error:
    print(f"Invalid control-plane address: {error}", file=sys.stderr)
    sys.exit(1)
PY
  then
    exit 1
  fi
  if ! ip -o -4 addr show | awk '{split($4, address, "/"); print address[1]}' | grep -Fx "$node_ip" >/dev/null; then
    printf 'The control-plane address %s is not assigned to this host.\n' "$node_ip" >&2
    exit 1
  fi
fi

if [[ ! -d /run/systemd/system ]]; then
  printf 'This setup requires a systemd-based Ubuntu host, not a container or WSL session.\n' >&2
  exit 1
fi
if awk 'NR > 1 {found=1} END {exit !found}' /proc/swaps; then
  printf 'Active swap detected. Disable swap and make that change persistent before running kubeadm.\n' >&2
  exit 1
fi
if [[ "$role" == control-plane ]] && (($(getconf _NPROCESSORS_ONLN) < 2)); then
  printf 'A control-plane host needs at least two CPUs.\n' >&2
  exit 1
fi

printf '\nThis will configure containerd, kernel networking, and Kubernetes %s on this %s host.\n' "$kubernetes_minor" "$role"
printf 'It will not change AWS security groups or reset existing clusters.\n'
if ! read -r -p 'Continue with host setup? [y/N]: ' confirmation; then
  printf '\nCluster setup cancelled.\n'
  exit 0
fi
if [[ ! "$confirmation" =~ ^[Yy]([Ee][Ss])?$ ]]; then
  printf 'Cluster setup cancelled.\n'
  exit 0
fi

for path in /etc/kubernetes/admin.conf /etc/kubernetes/kubelet.conf \
  /etc/kubernetes/pki/ca.crt /etc/kubernetes/manifests/kube-apiserver.yaml \
  /var/lib/kubelet/config.yaml /var/lib/etcd/member; do
  if sudo test -e "$path"; then
    printf 'Existing Kubernetes state detected at %s. Refusing to modify this node.\n' "$path" >&2
    exit 1
  fi
done

if [[ "$role" == control-plane && ( -e "$HOME/.kube/devops-tools-admin.conf" || -L "$HOME/.kube/devops-tools-admin.conf" ) ]]; then
  printf 'Refusing to overwrite the existing kubeconfig at %s.\n' "$HOME/.kube/devops-tools-admin.conf" >&2
  exit 1
fi

existing_runtime=false
if command -v containerd >/dev/null 2>&1; then
  existing_runtime=true
  if ! runtime_config="$(sudo containerd config dump)" || ! printf '%s\n' "$runtime_config" | containerd_config_compatible; then
    printf 'Existing containerd must have CRI enabled and SystemdCgroup=true. This script will not overwrite its configuration.\n' >&2
    exit 1
  fi
  if ! sudo systemctl is-active --quiet containerd || ! sudo test -S /run/containerd/containerd.sock; then
    printf 'Existing containerd must be running with /run/containerd/containerd.sock available.\n' >&2
    exit 1
  fi
elif sudo test -e /etc/containerd/config.toml; then
  printf 'An existing containerd configuration was found; refusing to overwrite it.\n' >&2
  exit 1
fi

repo_file=/etc/apt/sources.list.d/devops-tools-kubernetes.list
key_file=/etc/apt/keyrings/devops-tools-kubernetes.gpg
repo_line="deb [signed-by=$key_file] https://pkgs.k8s.io/core:/stable:/v${kubernetes_minor}/deb/ /"
if [[ -e "$repo_file" || -L "$repo_file" ]]; then
  if [[ -L "$repo_file" ]] || ! grep -Fx "$repo_line" "$repo_file" >/dev/null || [[ ! -f "$key_file" ]]; then
    printf 'Existing Kubernetes repository configuration conflicts with this selection: %s\n' "$repo_file" >&2
    exit 1
  fi
elif [[ -e "$key_file" || -L "$key_file" ]]; then
  printf 'Refusing to overwrite the existing Kubernetes key: %s\n' "$key_file" >&2
  exit 1
fi

module_file=/etc/modules-load.d/devops-tools-kubernetes.conf
sysctl_file=/etc/sysctl.d/90-devops-tools-kubernetes.conf
if [[ -L "$module_file" || -L "$sysctl_file" ]]; then
  printf 'Refusing to overwrite a symlinked Kubernetes host configuration.\n' >&2
  exit 1
fi
if [[ -e "$module_file" ]] && ! cmp -s "$module_file" <(printf 'overlay\nbr_netfilter\n'); then
  printf 'Refusing to overwrite existing module configuration: %s\n' "$module_file" >&2
  exit 1
fi
if [[ -e "$sysctl_file" ]] && ! cmp -s "$sysctl_file" <(printf 'net.ipv4.ip_forward = 1\nnet.bridge.bridge-nf-call-iptables = 1\n'); then
  printf 'Refusing to overwrite existing sysctl configuration: %s\n' "$sysctl_file" >&2
  exit 1
fi

sudo apt-get update
sudo apt-get install -y ca-certificates curl gpg

work_dir="$(mktemp -d)"
trap 'rm -rf -- "$work_dir"' EXIT

if [[ ! -f "$repo_file" ]]; then
  curl -fsSL "https://pkgs.k8s.io/core:/stable:/v${kubernetes_minor}/deb/Release.key" -o "$work_dir/kubernetes.asc"
  gpg --dearmor < "$work_dir/kubernetes.asc" > "$work_dir/kubernetes.gpg"
  sudo install -d -m 0755 /etc/apt/keyrings
  sudo install -m 0644 "$work_dir/kubernetes.gpg" "$key_file"
  printf '%s\n' "$repo_line" | sudo tee "$repo_file" >/dev/null
fi

sudo apt-get update
version_list="$(apt-cache madison kubeadm)"
mapfile -t package_versions < <(
  printf '%s\n' "$version_list" |
    awk -F '|' -v prefix="${kubernetes_minor}." '
      NF >= 2 {gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); if (index($2, prefix) == 1) print $2}
    ' | sort -Vr -u
)
if ((${#package_versions[@]} == 0)); then
  printf 'No kubeadm packages are available for Kubernetes %s.\n' "$kubernetes_minor" >&2
  exit 1
fi
printf '\nAvailable Kubernetes %s package versions:\n' "$kubernetes_minor"
for index in "${!package_versions[@]}"; do
  printf '%d) %s\n' "$((index + 1))" "${package_versions[$index]}"
done
read -r -p 'Select the same package version on all nodes: ' package_choice
if [[ ! "$package_choice" =~ ^[1-9][0-9]*$ ]] || (( ${#package_choice} > 6 )) || ((package_choice > ${#package_versions[@]})); then
  printf 'Invalid package version selection.\n' >&2
  exit 2
fi
package_version="${package_versions[$((package_choice - 1))]}"
for package in kubelet kubectl; do
  if ! apt-cache madison "$package" | awk -F '|' '{gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2}' | grep -Fx "$package_version" >/dev/null; then
    printf 'The matching %s version %s is unavailable.\n' "$package" "$package_version" >&2
    exit 1
  fi
done
for package in kubeadm kubelet kubectl; do
  package_status="$(dpkg-query -W -f='${db:Status-Status} ${Version}\n' "$package" 2>/dev/null || true)"
  if [[ "$package_status" == installed\ * && "$package_status" != "installed $package_version" ]]; then
    printf 'Existing %s has a different version (%s); refusing to replace it.\n' "$package" "$package_status" >&2
    exit 1
  fi
done

if [[ "$existing_runtime" == false ]]; then
  sudo apt-get install -y containerd
  config_version="$(containerd config default | awk '$1 == "version" && $2 == "=" && !found {print $3; found=1}')"
  case "$config_version" in
    2) runtime_plugin=io.containerd.grpc.v1.cri ;;
    3|4) runtime_plugin=io.containerd.cri.v1.runtime ;;
    *) printf 'Unsupported containerd config version: %s\n' "$config_version" >&2; exit 1 ;;
  esac
  sudo install -d -m 0755 /etc/containerd
  printf 'version = %s\n[plugins."%s".containerd.runtimes.runc.options]\n  SystemdCgroup = true\n' \
    "$config_version" "$runtime_plugin" | sudo tee /etc/containerd/config.toml >/dev/null
  sudo systemctl enable --now containerd
  sudo systemctl restart containerd
fi

printf 'overlay\nbr_netfilter\n' | sudo tee "$module_file" >/dev/null
sudo modprobe overlay
sudo modprobe br_netfilter
printf 'net.ipv4.ip_forward = 1\nnet.bridge.bridge-nf-call-iptables = 1\n' | sudo tee "$sysctl_file" >/dev/null
sudo sysctl -w net.ipv4.ip_forward=1 net.bridge.bridge-nf-call-iptables=1

sudo apt-get install -y "kubeadm=$package_version" "kubelet=$package_version" "kubectl=$package_version"
sudo apt-mark hold kubeadm kubelet kubectl
sudo systemctl enable --now kubelet

printf 'Kubernetes %s and the node runtime are prepared.\n' "$package_version"

if [[ "$role" == control-plane ]]; then
  calico_base=https://raw.githubusercontent.com/projectcalico/calico/v3.33.1/manifests
  if [[ "$kubernetes_minor" == 1.35 ]]; then
    calico_crds=v3_projectcalico_org-v1beta1.yaml
  else
    calico_crds=v3_projectcalico_org.yaml
  fi
  curl -fL --retry 3 "$calico_base/$calico_crds" -o "$work_dir/calico-crds.yaml"
  curl -fL --retry 3 "$calico_base/tigera-operator.yaml" -o "$work_dir/tigera-operator.yaml"

  kubernetes_version="${package_version%%-*}"
  sudo /usr/bin/kubeadm init \
    --kubernetes-version "v$kubernetes_version" \
    --apiserver-advertise-address "$node_ip" \
    --pod-network-cidr "$pod_cidr" \
    --service-cidr "$service_cidr" \
    --cri-socket unix:///run/containerd/containerd.sock \
    --skip-token-print

  if [[ ! -d "$HOME/.kube" ]]; then
    mkdir -m 0700 "$HOME/.kube"
  fi
  sudo install -o "$(id -u)" -g "$(id -g)" -m 0600 \
    /etc/kubernetes/admin.conf "$HOME/.kube/devops-tools-admin.conf"

  sudo /usr/bin/kubectl --kubeconfig=/etc/kubernetes/admin.conf apply --server-side -f "$work_dir/calico-crds.yaml"
  sudo /usr/bin/kubectl --kubeconfig=/etc/kubernetes/admin.conf apply --server-side -f "$work_dir/tigera-operator.yaml"
  sudo /usr/bin/kubectl --kubeconfig=/etc/kubernetes/admin.conf \
    wait --for=condition=Established crd/installations.operator.tigera.io --timeout=120s
  sudo /usr/bin/kubectl --kubeconfig=/etc/kubernetes/admin.conf apply -f - <<EOF
apiVersion: operator.tigera.io/v1
kind: Installation
metadata:
  name: default
spec:
  variant: Calico
  calicoNetwork:
    bgp: Disabled
    nodeAddressAutodetectionV4:
      kubernetes: NodeInternalIP
    ipPools:
      - cidr: "$pod_cidr"
        encapsulation: VXLAN
        natOutgoing: Enabled
        nodeSelector: all()
EOF

  printf '\nControl plane initialized; Calico installation has been submitted.\n'
  printf 'Use this kubeconfig in your current shell:\n  export KUBECONFIG=%q\n' "$HOME/.kube/devops-tools-admin.conf"
  printf 'Check readiness with:\n  /usr/bin/kubectl get nodes\n  /usr/bin/kubectl get tigerastatus\n'
  printf 'Generate a worker join command on this control plane:\n  sudo kubeadm token create --print-join-command\n'
  printf 'The join command contains a secret. Transfer it securely; do not paste it into chat.\n'
else
  printf '\nOn the control-plane host, generate a join command with:\n  sudo kubeadm token create --print-join-command\n'
  printf 'Transfer that command securely. The following input is hidden and will not be echoed.\n'
  if ! read -r -s -p 'Paste the worker join command: ' join_command; then
    printf '\nNo join command received.\n' >&2
    exit 1
  fi
  printf '\n'
  if ! parse_worker_join_command "$join_command"; then
    unset join_command
    exit 2
  fi
  unset join_command

  join_config="$work_dir/join.yaml"
  umask 077
  printf 'apiVersion: kubeadm.k8s.io/v1beta4\nkind: JoinConfiguration\nnodeRegistration:\n  criSocket: unix:///run/containerd/containerd.sock\ndiscovery:\n  bootstrapToken:\n    apiServerEndpoint: "%s"\n    token: "%s"\n    caCertHashes:\n      - "%s"\n' \
    "$JOIN_ENDPOINT" "$JOIN_TOKEN" "$JOIN_CA_HASH" > "$join_config"
  unset JOIN_ENDPOINT JOIN_TOKEN JOIN_CA_HASH
  sudo /usr/bin/kubeadm join --config "$join_config"
  rm -f -- "$join_config"
  printf 'Worker join completed. Check node readiness from the control plane.\n'
fi
