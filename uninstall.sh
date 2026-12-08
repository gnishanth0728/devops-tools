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
  local found_install=false
  local executable
  local link_path
  local link_target

  for executable in go gofmt; do
    link_path="/usr/local/bin/$executable"
    link_target="$(readlink "$link_path" 2>/dev/null || true)"
    if [[ "$link_target" == "/usr/local/go/bin/$executable" ]]; then
      sudo rm -f -- "$link_path" || return $?
      found_install=true
    fi
  done

  if [[ -d /usr/local/go ]]; then
    sudo rm -rf -- /usr/local/go || return $?
    found_install=true
  fi

  mapfile -t installed_go_packages < <(
    dpkg-query -W -f='${db:Status-Status} ${binary:Package}\n' 'golang-go' 'golang-*-go' 2>/dev/null |
      awk '$1 == "installed" { print $2 }'
  )

  if ((${#installed_go_packages[@]})); then
    sudo apt-get remove -y "${installed_go_packages[@]}" || return $?
    found_install=true
  fi

  if [[ "$found_install" == false ]]; then
    printf 'No Ubuntu Go packages were found.\n'
  fi
}

remove_python_apt() {
  local default_python_package
  default_python_package="$(basename "$(readlink -f /usr/bin/python3)")"

  mapfile -t installed_python_packages < <(
    dpkg-query -W -f='${db:Status-Status} ${binary:Package}\n' 'python3.[0-9]*' 2>/dev/null |
      awk '$1 == "installed" && $2 ~ /^python3\.[0-9]+$/ { print $2 }' |
      sort -V
  )

  removable_python_packages=()
  for package in "${installed_python_packages[@]}"; do
    if [[ "$package" != "$default_python_package" ]]; then
      removable_python_packages+=("$package")
    fi
  done

  python_remove_packages=()
  if ((${#removable_python_packages[@]})); then
    printf 'Optional Python interpreters (default %s is protected):\n' "$default_python_package"
    for index in "${!removable_python_packages[@]}"; do
      printf '%d) %s\n' "$((index + 1))" "${removable_python_packages[$index]}"
    done
    printf '0) Keep all interpreters\n'

    read -r -p 'Select an interpreter to remove: ' selection
    if [[ ! "$selection" =~ ^[0-9]+$ ]] || ((selection > ${#removable_python_packages[@]})); then
      printf 'Invalid selection.\n' >&2
      return 2
    fi
    if ((selection > 0)); then
      python_remove_packages+=("${removable_python_packages[$((selection - 1))]}")
    fi
  else
    printf 'The system Python (%s) will be preserved.\n' "$default_python_package"
  fi

  mapfile -t installed_venv_packages < <(
    dpkg-query -W -f='${db:Status-Status} ${binary:Package}\n' 'python3-venv' 'python3.[0-9]*-venv' 2>/dev/null |
      awk '$1 == "installed" { print $2 }' |
      sort -u
  )

  for package in python3-pip "${installed_venv_packages[@]}"; do
    if dpkg-query -W -f='${db:Status-Status}\n' "$package" 2>/dev/null | grep -qx 'installed'; then
      python_remove_packages+=("$package")
    fi
  done

  if ((${#python_remove_packages[@]})); then
    sudo apt-get remove -y "${python_remove_packages[@]}"
  else
    printf 'No optional Python packages were found.\n'
  fi
}

remove_python() {
  local pyenv_root="${PYENV_ROOT:-$HOME/.pyenv}"
  local pyenv_bin="$pyenv_root/bin/pyenv"
  local choice selection index
  local -a versions=()

  printf '1) Remove a pyenv Python version\n'
  printf '2) Manage Ubuntu Python packages\n'
  printf '0) Cancel\n'
  if ! read -r -p 'Select an option: ' choice; then
    return 1
  fi
  case "$choice" in
    0) printf 'Python removal cancelled.\n'; return 0 ;;
    2) remove_python_apt; return $? ;;
    1) ;;
    *) printf 'Invalid selection.\n' >&2; return 2 ;;
  esac

  if [[ ! -x "$pyenv_bin" ]]; then
    printf 'No pyenv installation was found at %s.\n' "$pyenv_root"
    return 0
  fi
  local installed_versions
  installed_versions="$(PYENV_ROOT="$pyenv_root" "$pyenv_bin" versions --bare)" || return $?
  mapfile -t versions < <(printf '%s\n' "$installed_versions" | awk '/^[0-9]+\.[0-9]+\.[0-9]+$/ {print}')
  if ((${#versions[@]} == 0)); then
    printf 'No installed pyenv CPython versions were found.\n'
    return 0
  fi
  printf 'Installed pyenv Python versions:\n'
  for index in "${!versions[@]}"; do
    printf '%d) %s\n' "$((index + 1))" "${versions[$index]}"
  done
  if ! read -r -p 'Select a version to remove (0 to cancel): ' selection; then
    return 1
  fi
  if [[ "$selection" == 0 ]]; then
    printf 'Python removal cancelled.\n'
    return 0
  fi
  if [[ ! "$selection" =~ ^[1-9][0-9]*$ ]] || ((selection > ${#versions[@]})); then
    printf 'Invalid selection.\n' >&2
    return 2
  fi
  PYENV_ROOT="$pyenv_root" "$pyenv_bin" uninstall -f "${versions[$((selection - 1))]}"
}

remove_ant() {
  sudo rm -f -- /usr/local/bin/ant || return $?
  sudo rm -rf -- /opt/ant
}

remove_gradle() {
  sudo rm -f -- /usr/local/bin/gradle || return $?
  sudo rm -rf -- /opt/gradle
}

remove_sphinx() {
  sudo rm -f -- /usr/local/bin/sphinx-build /usr/local/bin/sphinx-quickstart || return $?
  sudo rm -rf -- /opt/sphinx
}

remove_bazel() {
  sudo rm -f -- /usr/local/bin/bazel
}

remove_jenkins() {
  if dpkg-query -W -f='${db:Status-Status}\n' jenkins 2>/dev/null | grep -qx 'installed'; then
    if systemctl cat jenkins >/dev/null 2>&1; then
      sudo systemctl disable --now jenkins || return $?
    fi
    sudo apt-get remove -y jenkins || return $?
  fi

  local state_dir="$HOME/.local/state/devops-tools/jenkins"
  if [[ -f "$state_dir/created-repository" ]]; then
    sudo rm -f -- /etc/apt/sources.list.d/devops-tools-jenkins.list \
      /usr/share/keyrings/devops-tools-jenkins.asc || return $?
  fi
  rm -rf -- "$state_dir"
  printf 'Jenkins removed. Data under /var/lib/jenkins was preserved.\n'
}

remove_sonarqube() {
  local state_dir="$HOME/.local/state/devops-tools/sonarqube"
  local original_value
  local configured_value
  local current_value

  if [[ -f "$state_dir/created-service" ]]; then
    sudo systemctl disable --now sonarqube || return $?
    sudo rm -f -- /etc/systemd/system/sonarqube.service || return $?
    sudo systemctl daemon-reload
  fi

  if [[ -f "$state_dir/created-sysctl" ]]; then
    for setting in vm.max_map_count fs.file-max; do
      original_value="$(<"$state_dir/original-${setting//./-}")"
      configured_value="$(<"$state_dir/configured-${setting//./-}")"
      current_value="$(sysctl -n "$setting")"
      if [[ "$current_value" == "$configured_value" ]]; then
        sudo sysctl -w "$setting=$original_value" || return $?
      fi
    done
    sudo rm -f -- /etc/sysctl.d/90-devops-tools-sonarqube.conf || return $?
  fi

  if [[ -f "$state_dir/created-config" && -f /etc/sonarqube/sonar.properties ]]; then
    preserve_uninstall_backup /etc/sonarqube/sonar.properties sonar-properties || return $?
    sudo rmdir /etc/sonarqube 2>/dev/null || true
  fi

  if [[ -f "$state_dir/installed-versions" ]]; then
    while IFS= read -r version_dir; do
      [[ -n "$version_dir" ]] && sudo rm -rf -- "$version_dir"
    done < "$state_dir/installed-versions"
  fi
  sudo rm -f -- /opt/sonarqube/current
  sudo rmdir /opt/sonarqube 2>/dev/null || true

  rm -rf -- "$state_dir"
  printf 'SonarQube removed. Its user data in /var/lib/sonarqube and logs in /var/log/sonarqube were preserved.\n'
}

remove_helm() {
  if dpkg-query -W -f='${db:Status-Status}\n' helm 2>/dev/null | grep -qx 'installed'; then
    sudo apt-get remove -y helm || return $?
  fi

  sudo rm -f -- /usr/local/bin/helm \
    /etc/apt/sources.list.d/helm-stable-debian.list \
    /usr/share/keyrings/helm.gpg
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

preserve_uninstall_backup() {
  local source_path="$1"
  local backup_name="$2"
  local backup_root="$HOME/.local/backups/devops-tools/uninstalled"
  local backup_path

  [[ -e "$source_path" ]] || return 0
  install -d -m 0700 "$backup_root" || return $?
  backup_path="$backup_root/${backup_name}.$(date +%Y%m%d%H%M%S).$$"
  mv -- "$source_path" "$backup_path"
  printf 'Preserved %s at %s\n' "$source_path" "$backup_path"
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
  local state_dir="$HOME/.local/state/devops-tools/terminal-theme"
  local current_shell
  local original_shell
  local colors_config="$HOME/.oh-my-zsh/custom/colors.zsh"
  local plugin

  remove_managed_config "$HOME/.bashrc" \
    '# >>> devops-tools terminal theme >>>' \
    '# <<< devops-tools terminal theme <<<' || return $?
  remove_managed_config "$HOME/.zshrc" \
    '# >>> devops-tools Zsh/Powerline theme >>>' \
    '# <<< devops-tools Zsh/Powerline theme <<<' || return $?
  remove_managed_config "$HOME/.zshrc" \
    '# >>> devops-tools Oh My Posh >>>' \
    '# <<< devops-tools Oh My Posh <<<' || return $?
  remove_managed_config "$HOME/.zshrc" \
    '# >>> devops-tools terminal theme >>>' \
    '# <<< devops-tools terminal theme <<<' || return $?
  remove_managed_config "$HOME/.tmux.conf" \
    '# >>> devops-tools Powerline tmux >>>' \
    '# <<< devops-tools Powerline tmux <<<' || return $?
  remove_managed_config "$HOME/.vimrc" \
    '" >>> devops-tools Vim colors >>>' \
    '" <<< devops-tools Vim colors <<<' || return $?
  remove_managed_config "$HOME/.nanorc" \
    '## >>> devops-tools Nano colors >>>' \
    '## <<< devops-tools Nano colors <<<' || return $?

  if [[ -d "$HOME/.oh-my-zsh/custom" ]]; then
    remove_managed_config "$colors_config" \
      '# >>> devops-tools autosuggestion colors >>>' \
      '# <<< devops-tools autosuggestion colors <<<' || return $?
    if [[ -f "$state_dir/created-colors-config" && -f "$colors_config" ]]; then
      if ! grep -q '[^[:space:]]' "$colors_config"; then
        rm -f -- "$colors_config" || return $?
      fi
    fi
  fi

  if [[ -f "$state_dir/original-shell" ]]; then
    original_shell="$(<"$state_dir/original-shell")"
    current_shell="$(getent passwd "$USER" | cut -d: -f7)"
    if [[ -n "$original_shell" && "$current_shell" != "$original_shell" ]]; then
      if ! grep -Fxq "$original_shell" /etc/shells; then
        printf 'Original shell %s is not listed in /etc/shells; not changing your login shell.\n' "$original_shell" >&2
        return 1
      fi
      sudo chsh -s "$original_shell" "$USER" || return $?
    fi
  fi

  if [[ -f "$state_dir/created-oh-my-zsh" ]]; then
    preserve_uninstall_backup "$HOME/.oh-my-zsh" oh-my-zsh || return $?
  else
    for plugin in zsh-autosuggestions zsh-syntax-highlighting; do
      if [[ -f "$state_dir/created-plugin-$plugin" ]]; then
        rm -rf -- "$HOME/.oh-my-zsh/custom/plugins/$plugin" || return $?
      fi
    done
  fi

  if [[ -f "$state_dir/created-powerline-config" ]]; then
    preserve_uninstall_backup "$HOME/.local/share/devops-tools/powerline-config" powerline-config || return $?
  fi

  if [[ -f "$state_dir/created-oh-my-posh" ]]; then
    preserve_uninstall_backup "$HOME/.local/share/devops-tools/oh-my-posh" oh-my-posh || return $?
  fi

  if [[ -f "$state_dir/created-meslo-fonts" ]]; then
    font_dir="$HOME/.local/share/fonts/MesloLGS-NF"
    preserve_uninstall_backup "$font_dir" meslo-nerd-font || return $?
    if command -v fc-cache >/dev/null 2>&1; then
      fc-cache -f "$HOME/.local/share/fonts" >/dev/null 2>&1 || true
    fi
  fi

  if [[ -f "$state_dir/installed-packages" ]]; then
    mapfile -t owned_packages < "$state_dir/installed-packages"
    installed_owned_packages=()
    for package in "${owned_packages[@]}"; do
      if dpkg-query -W -f='${db:Status-Status}\n' "$package" 2>/dev/null | grep -qx 'installed'; then
        installed_owned_packages+=("$package")
      fi
    done
    if ((${#installed_owned_packages[@]})); then
      sudo apt-get remove -y "${installed_owned_packages[@]}" || return $?
    fi
  fi

  rm -rf -- "$state_dir"
  printf 'Zsh, Oh My Zsh, Oh My Posh, Powerline, tmux, plugins, and editor configuration removed. Backups were kept under ~/.local/backups/devops-tools.\n'
}

remove_system_info() {
  local motd_target=/etc/update-motd.d/90-devops-tools-info
  local motd_source="$script_dir/system_info/show_system_info.sh"

  if [[ ! -e "$motd_target" && ! -L "$motd_target" ]]; then
    printf 'System information login banner is not installed.\n'
    return 0
  fi
  if [[ -L "$motd_target" ]] || ! cmp -s "$motd_source" "$motd_target"; then
    printf 'Refusing to remove a modified or unrelated MOTD script: %s\n' "$motd_target" >&2
    return 1
  fi
  sudo rm -- "$motd_target"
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
  printf '6) Node.js and npm\n'
  printf '7) Java (select installed OpenJDK package)\n'
  printf '8) kubectl\n'
  printf '9) Maven\n'
  printf '10) Python versions (pyenv or Ubuntu packages)\n'
  printf '11) Terraform\n'
  printf '12) Git\n'
  printf '13) jq and yq\n'
  printf '14) Ansible\n'
  printf '15) Packer\n'
  printf '16) eksctl\n'
  printf '17) kubectx and kubens\n'
  printf '18) Ubuntu Essentials (keeps shared prerequisites)\n'
  printf '19) Zsh + Oh My Posh Kali theme\n'
  printf '20) Ant\n'
  printf '21) Gradle\n'
  printf '22) Sphinx\n'
  printf '23) Bazel\n'
  printf '24) Networking and DNS tools\n'
  printf '25) Jenkins (preserves /var/lib/jenkins)\n'
  printf '26) SonarQube (preserves user data)\n'
  printf '27) Argo CD CLI (preserves config and cluster resources)\n'
  printf '28) Ubuntu / EC2 login banner\n'
  printf 'q) Return to the installer\n'

  if ! read -r -p 'Select a tool to remove: ' choice; then
    printf '\nNo selection received; exiting.\n'
    exit 0
  fi

  case "$choice" in
    q|Q)
      exit 0
      ;;
    1|2|3|4|5|6|7|8|9|10|11|12|13|14|15|16|17|18|19|20|21|22|23|24|25|26|27|28)
      ;;
    *)
      printf 'Invalid option. Choose 1-28, or q.\n' >&2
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
      run_removal Helm remove_helm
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
      run_removal Python remove_python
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
      run_removal 'Zsh/Powerline theme' remove_terminal_theme
      ;;
    20)
      run_removal Ant remove_ant
      ;;
    21)
      run_removal Gradle remove_gradle
      ;;
    22)
      run_removal Sphinx remove_sphinx
      ;;
    23)
      run_removal Bazel remove_bazel
      ;;
    24)
      run_removal 'Networking/DNS tools' sudo apt-get remove -y dnsutils iproute2 iputils-ping traceroute mtr-tiny netcat-openbsd tcpdump whois
      ;;
    25)
      run_removal Jenkins remove_jenkins
      ;;
    26)
      run_removal SonarQube remove_sonarqube
      ;;
    27)
      run_removal 'Argo CD CLI' sudo rm -f -- /usr/local/bin/argocd
      ;;
    28)
      run_removal 'Ubuntu / EC2 login banner' remove_system_info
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
