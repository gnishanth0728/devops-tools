#!/usr/bin/env bash

set -u

os_name='Unknown'
if [[ -r /etc/os-release ]]; then
  source /etc/os-release
  os_name="${PRETTY_NAME:-Unknown}"
fi

print_info() {
  printf '  %-22s %s\n' "$1" "$2"
}

metadata_token=''
if command -v curl >/dev/null 2>&1; then
  metadata_token="$(curl --noproxy '*' --connect-timeout 0.3 --max-time 1 -fsS \
    -X PUT -H 'X-aws-ec2-metadata-token-ttl-seconds: 60' \
    http://169.254.169.254/latest/api/token 2>/dev/null || true)"
fi

metadata() {
  local value
  if [[ -z "$metadata_token" ]]; then
    printf 'Unavailable'
    return
  fi
  value="$(curl --noproxy '*' --connect-timeout 0.3 --max-time 1 -fsS \
    -H "X-aws-ec2-metadata-token: $metadata_token" \
    "http://169.254.169.254/latest/meta-data/$1" 2>/dev/null || true)"
  printf '%s' "${value:-Unavailable}"
}

load_average="$(awk '{print $1, $2, $3}' /proc/loadavg 2>/dev/null || printf 'Unavailable')"
memory_usage="$(awk '/^MemTotal:/ {total=$2} /^MemAvailable:/ {available=$2} END {if (total > 0) printf "%.1f%% used", (total - available) * 100 / total; else print "Unavailable"}' /proc/meminfo 2>/dev/null || printf 'Unavailable')"
swap_usage="$(awk '/^SwapTotal:/ {total=$2} /^SwapFree:/ {free=$2} END {if (total > 0) printf "%.1f%% used", (total - free) * 100 / total; else print "Not configured"}' /proc/meminfo 2>/dev/null || printf 'Unavailable')"
disk_usage="$(df -hP / 2>/dev/null | awk 'NR == 2 {printf "%s of %s (%s used)", $3, $2, $5}')"
process_count="$(ps -e --no-headers 2>/dev/null | wc -l | tr -d '[:space:]')"
user_count="$(who 2>/dev/null | awk 'END {print NR+0}')"
primary_ip=""
if command -v ip >/dev/null 2>&1; then
  primary_ip="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for (field=1; field<=NF; field++) if ($field == "src") {print $(field+1); exit}}' || true)"
fi
if [[ -z "$primary_ip" ]]; then
  primary_ip="$(hostname -I 2>/dev/null | awk '{print $1}' || true)"
fi
cpu_count="$(getconf _NPROCESSORS_ONLN 2>/dev/null || printf 'Unavailable')"
system_uptime="$(uptime -p 2>/dev/null || printf 'Unavailable')"

if [[ -n "$metadata_token" ]]; then
  printf '\n  Welcome to Ubuntu on AWS EC2\n'
else
  printf '\n  Welcome to Ubuntu Linux\n'
fi
printf '  System information\n'
printf '  %s\n' '----------------------------------------------------------'
print_info 'As of' "$(date '+%Y-%m-%d %H:%M:%S %Z')"
print_info 'Operating system' "$os_name"
print_info 'Hostname' "$(hostname 2>/dev/null || printf 'Unavailable')"
print_info 'Kernel' "$(uname -r)"
print_info 'Architecture' "$(uname -m)"
print_info 'CPU cores' "$cpu_count"
print_info 'Uptime' "$system_uptime"
print_info 'Load (1/5/15 min)' "$load_average"
print_info 'Processes' "$process_count"
print_info 'Logged-in sessions' "$user_count"
print_info 'Root filesystem' "${disk_usage:-Unavailable}"
print_info 'Memory' "$memory_usage"
print_info 'Swap' "$swap_usage"
print_info 'Primary local IP' "${primary_ip:-Unavailable}"

printf '\n  EC2 Instance\n'
printf '  %s\n' '----------------------------------------------------------'
if [[ -n "$metadata_token" ]]; then
  print_info 'Instance ID' "$(metadata instance-id)"
  print_info 'Instance type' "$(metadata instance-type)"
  print_info 'Region' "$(metadata placement/region)"
  print_info 'Availability zone' "$(metadata placement/availability-zone)"
  print_info 'Private IPv4' "$(metadata local-ipv4)"
  print_info 'Public IPv4' "$(metadata public-ipv4)"
else
  printf '  EC2 metadata unavailable (not EC2 or IMDSv2 is disabled).\n'
fi
printf '\n'
