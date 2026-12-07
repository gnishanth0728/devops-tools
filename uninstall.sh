#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/lib/installer_common.sh"
require_ubuntu

removed_tools=()
failed_tools=()

remove_java() {
  mapfile -t installed_java_packages < <(
    dpkg-query -W -f='${db:Status-Status} ${binary:Package}\n' 'openjdk-*-jdk' 2>/dev/null |
      awk '$1 == "installed" { print $2 }' |
      sort -V
  )

  if ((${#installed_java_packages[@]} == 0)); then
    printf 'No installed OpenJDK JDK packages were found.\n'
    return 0
  fi

  printf 'Installed OpenJDK packages:\n'
  for index in "${!installed_java_packages[@]}"; do
    printf '%d) %s\n' "$((index + 1))" "${installed_java_packages[$index]}"
  done

  read -r -p 'Select a package to remove: ' selection
  if [[ ! "$selection" =~ ^[0-9]+$ ]] || ((selection < 1 || selection > ${#installed_java_packages[@]})); then
    printf 'Invalid selection.\n' >&2
    return 2
  fi

  selected_package="${installed_java_packages[$((selection - 1))]}"
  java_major="${selected_package#openjdk-}"
  java_major="${java_major%%-*}"
  mapfile -t java_version_packages < <(
    dpkg-query -W -f='${db:Status-Status} ${binary:Package}\n' "openjdk-${java_major}-*" 2>/dev/null |
      awk '$1 == "installed" { print $2 }'
  )

  if ((${#java_version_packages[@]})); then
    sudo apt-get remove -y "${java_version_packages[@]}"
  else
    sudo apt-get remove -y "$selected_package"
  fi
}

remove_go() {
  mapfile -t installed_go_packages < <(
    dpkg-query -W -f='${db:Status-Status} ${binary:Package}\n' 'golang-go' 'golang-*-go' 2>/dev/null |
      awk '$1 == "installed" { print $2 }'
  )

  if ((${#installed_go_packages[@]} == 0)); then
    printf 'No Ubuntu Go packages were found.\n'
    return 0
  fi

  sudo apt-get remove -y "${installed_go_packages[@]}"
}

remove_nodejs() {
  for executable in node npm npx; do
    link_path="/usr/local/bin/$executable"
    link_target="$(readlink "$link_path" 2>/dev/null || true)"
    if [[ "$link_target" == "/opt/nodejs/current/bin/$executable" ]]; then
      sudo rm -f -- "$link_path" || return $?
    fi
  done

  if [[ -d /opt/nodejs ]]; then
    sudo find /opt/nodejs -mindepth 1 -maxdepth 1 \
      \( -type d -name 'node-v*-linux-*' -o -type l -name current \) \
      -exec rm -rf -- {} + || return $?
    sudo rmdir /opt/nodejs 2>/dev/null || true
  fi
}

remove_aws_cli() {
  for executable in aws aws_completer; do
    local link_path="/usr/local/bin/$executable"
    local link_target
    link_target="$(readlink "$link_path" 2>/dev/null || true)"
    if [[ "$link_target" == /usr/local/aws-cli/* ]]; then
      sudo rm -f -- "$link_path" || return $?
    fi
  done

  sudo rm -rf -- /usr/local/aws-cli
}

remove_managed_config() {
  local config_file="$1"
  local start_marker="$2"
  local end_marker="$3"
  local temporary_file

  if [[ -f "$config_file" ]]; then
    temporary_file="$(mktemp)" || return $?
    if ! awk -v start_marker="$start_marker" -v end_marker="$end_marker" '
      $0 == start_marker { inside=1; next }
      $0 == end_marker { inside=0; next }
      !inside { print }
    ' "$config_file" > "$temporary_file"
    then
      rm -f -- "$temporary_file"
      return 1
    fi

    if cmp -s "$config_file" "$temporary_file"; then
      rm -f -- "$temporary_file" || return $?
    else
      chmod --reference="$config_file" "$temporary_file" || return $?
      mv -- "$temporary_file" "$config_file" || return $?
    fi
  fi
}

remove_terminal_theme() {
  remove_managed_config "$HOME/.bashrc" \
    '# >>> devops-tools terminal theme >>>' \
    '# <<< devops-tools terminal theme <<<' || return $?
  remove_managed_config "$HOME/.zshrc" \
    '# >>> devops-tools terminal theme >>>' \
    '# <<< devops-tools terminal theme <<<' || return $?
  remove_managed_config "$HOME/.vimrc" \
    '" >>> devops-tools Vim colors >>>' \
    '" <<< devops-tools Vim colors <<<' || return $?
  remove_managed_config "$HOME/.nanorc" \
    '## >>> devops-tools Nano colors >>>' \
    '## <<< devops-tools Nano colors <<<' || return $?
  sudo apt-get remove -y zsh-autosuggestions || return $?
  printf 'Theme and editor settings removed. Bash, Vim, Nano, Bash completion, and your login shell setting were preserved.\n'
}

run_removal() {
  local tool_name="$1"
  shift

  printf '\n== Removing %s ==\n' "$tool_name"
  if "$@"; then
    removed_tools+=("$tool_name")
    printf '%s removed successfully.\n' "$tool_name"
  else
    local exit_code=$?
    failed_tools+=("$tool_name")
    printf '%s removal failed (exit code %s).\n' "$tool_name" "$exit_code" >&2
  fi
}

while true; do
  printf '\nTool Uninstaller\n'
  printf '1) Docker (keeps images, containers, and volumes)\n'
  printf '2) Minikube (keeps clusters and configuration)\n'
  printf '3) AWS CLI (keeps ~/.aws configuration)\n'
  printf '4) Go\n'
  printf '5) Helm\n'
  printf '6) Node.js\n'
  printf '7) Java (select installed OpenJDK package)\n'
  printf '8) kubectl\n'
  printf '9) Maven\n'
  printf '10) Python pip/venv tools (keeps system Python)\n'
  printf '11) Terraform\n'
  printf '12) Git\n'
  printf '13) jq and yq\n'
  printf '14) Ansible\n'
  printf '15) Packer\n'
  printf '16) eksctl\n'
  printf '17) kubectx and kubens\n'
  printf '18) Ubuntu Essentials (keeps shared prerequisites)\n'
  printf '19) Kali-inspired Bash theme (keeps Bash installed)\n'
  printf 'q) Return to the installer\n'

  if ! read -r -p 'Select a tool to remove: ' choice; then
    printf '\nNo selection received; exiting.\n'
    exit 0
  fi

  case "$choice" in
    q|Q)
      exit 0
      ;;
    1|2|3|4|5|6|7|8|9|10|11|12|13|14|15|16|17|18|19)
      ;;
    *)
      printf 'Invalid option. Choose 1-19, or q.\n' >&2
      continue
      ;;
  esac

  read -r -p 'Confirm removal? [y/N]: ' confirmation
  if [[ ! "$confirmation" =~ ^[Yy]([Ee][Ss])?$ ]]; then
    printf 'Removal cancelled.\n'
    continue
  fi

  removed_tools=()
  failed_tools=()
  case "$choice" in
    1)
      run_removal Docker sudo apt-get remove -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
      printf 'Docker packages removed. Docker data and the docker group were preserved.\n'
      ;;
    2)
      run_removal Minikube sudo rm -f -- /usr/local/bin/minikube
      printf 'Minikube binary removed. Cluster data under ~/.minikube was preserved.\n'
      ;;
    3)
      run_removal 'AWS CLI' remove_aws_cli
      printf 'AWS CLI removed. AWS credentials and configuration were preserved.\n'
      ;;
    4)
      run_removal Go remove_go
      ;;
    5)
      run_removal Helm sudo apt-get remove -y helm
      ;;
    6)
      run_removal 'Node.js' remove_nodejs
      printf 'Node.js versions installed under /opt/nodejs were removed.\n'
      ;;
    7)
      run_removal Java remove_java
      ;;
    8)
      run_removal kubectl sudo rm -f -- /usr/local/bin/kubectl
      ;;
    9)
      run_removal Maven sudo apt-get remove -y maven
      ;;
    10)
      run_removal Python sudo apt-get remove -y python3-pip python3-venv
      ;;
    11)
      run_removal Terraform sudo apt-get remove -y terraform
      ;;
    12)
      run_removal Git sudo apt-get remove -y git
      ;;
    13)
      run_removal 'jq/yq' sudo apt-get remove -y jq yq
      ;;
    14)
      run_removal Ansible sudo apt-get remove -y ansible ansible-core
      ;;
    15)
      run_removal Packer sudo apt-get remove -y packer
      ;;
    16)
      run_removal eksctl sudo rm -f -- /usr/local/bin/eksctl
      ;;
    17)
      run_removal 'kubectx/kubens' sudo apt-get remove -y kubectx
      ;;
    18)
      run_removal 'Ubuntu Essentials' sudo apt-get remove -y wget zip build-essential make pkg-config dnsutils iproute2 htop tmux
      printf 'Optional utilities removed. Shared prerequisites were preserved.\n'
      ;;
    19)
      run_removal 'Zsh theme' remove_terminal_theme
      ;;
  esac

  printf '\nUninstall summary:\n'
  if ((${#removed_tools[@]})); then
    printf 'Removed: %s\n' "${removed_tools[*]}"
  else
    printf 'Removed: none\n'
  fi
  if ((${#failed_tools[@]})); then
    printf 'Failed: %s\n' "${failed_tools[*]}" >&2
  else
    printf 'Failed: none\n'
  fi
done
