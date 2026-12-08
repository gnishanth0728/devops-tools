#!/usr/bin/env bash

validate_cluster_cidrs() {
  python3 - "$@" <<'PY'
import ipaddress
import sys

try:
    networks = [ipaddress.ip_network(value, strict=True) for value in sys.argv[1:]]
    if len(networks) != 3 or any(network.version != 4 for network in networks):
        raise ValueError("exactly three IPv4 CIDRs are required")
    if networks[1].prefixlen > 24:
        raise ValueError("pod CIDR must contain at least one /24 node subnet")
    for index, network in enumerate(networks):
        for other in networks[index + 1:]:
            if network.overlaps(other):
                raise ValueError(f"{network} overlaps {other}")
except ValueError as error:
    print(f"Invalid cluster network: {error}", file=sys.stderr)
    sys.exit(1)
PY
}

containerd_config_compatible() {
    awk '
        /^[[:space:]]*disabled_plugins[[:space:]]*=/ && /cri/ { disabled = 1 }
        /^[[:space:]]*\[/ { in_runc = ($0 ~ /runtimes\.runc\.options\]/) }
        in_runc && $1 == "SystemdCgroup" && $2 == "=" && $3 == "true" { systemd = 1 }
        END { exit !(systemd && !disabled) }
    '
}

parse_worker_join_command() {
    local join_command="$1"
    local -a join_parts=()
    read -r -a join_parts <<< "$join_command"
    if [[ "${join_parts[0]:-}" == sudo ]]; then
        join_parts=("${join_parts[@]:1}")
    fi
    if ((${#join_parts[@]} != 7)) || [[ "${join_parts[0]}" != kubeadm || "${join_parts[1]}" != join || \
        "${join_parts[3]}" != --token || "${join_parts[5]}" != --discovery-token-ca-cert-hash || \
        ! "${join_parts[4]}" =~ ^[a-z0-9]{6}\.[a-z0-9]{16}$ || \
        ! "${join_parts[6]}" =~ ^sha256:[a-f0-9]{64}$ ]]; then
        printf 'Invalid worker join command. Generate a fresh kubeadm join command on the control plane.\n' >&2
        return 2
    fi
    if ! python3 - "${join_parts[2]}" <<'PY'
import ipaddress
import sys

try:
        host, port = sys.argv[1].rsplit(":", 1)
        address = ipaddress.ip_address(host)
        if address.version != 4 or address.is_global or address.is_loopback or address.is_link_local:
                raise ValueError("use the control plane's private IPv4 address")
        if not port.isdecimal() or not 1 <= int(port) <= 65535:
                raise ValueError("invalid API server port")
except ValueError as error:
        print(f"Invalid join endpoint: {error}", file=sys.stderr)
        sys.exit(1)
PY
    then
        return 2
    fi
    JOIN_ENDPOINT="${join_parts[2]}"
    JOIN_TOKEN="${join_parts[4]}"
    JOIN_CA_HASH="${join_parts[6]}"
}
