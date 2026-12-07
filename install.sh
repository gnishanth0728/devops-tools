#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

failed_tools=()
skipped_tools=()
installed_tools=()

run_installer() {
  local tool_name="$1"
  shift

  printf '\n== Installing %s ==\n' "$tool_name"
  if "$@"; then
    installed_tools+=("$tool_name")
    printf '%s installed successfully.\n' "$tool_name"
    return 0
  else
    local exit_code=$?
    failed_tools+=("$tool_name")
    printf '%s installation failed (exit code %s). Continuing.\n' "$tool_name" "$exit_code" >&2
    return "$exit_code"
  fi
}

install_all_tools() {
  installed_tools=()
  failed_tools=()
  skipped_tools=()
  local docker_installed=false

  if run_installer Docker bash "$script_dir/docker/install_docker.sh"; then
    docker_installed=true
  fi

  run_installer 'Ubuntu Essentials' bash "$script_dir/common_tools/install_common_tools.sh" || true
  run_installer Git bash "$script_dir/git/install_git.sh" || true
  run_installer 'jq/yq' bash "$script_dir/jq_yq/install_jq_yq.sh" || true
  run_installer Ansible bash "$script_dir/ansible/install_ansible.sh" || true
  run_installer 'AWS CLI' bash "$script_dir/aws_cli/install_aws_cli.sh" || true
  run_installer Go bash "$script_dir/go/install_go.sh" || true
  run_installer Helm bash "$script_dir/helm/install_helm.sh" || true
  run_installer 'Node.js' bash "$script_dir/node/install_node.sh" || true
  run_installer Java bash "$script_dir/java/install_java.sh" || true
  run_installer kubectl bash "$script_dir/kubectl/install_kubectl.sh" || true
  run_installer 'kubectx/kubens' bash "$script_dir/kubectx/install_kubectx.sh" || true
  run_installer Maven bash "$script_dir/maven/install_maven.sh" || true
  run_installer Packer bash "$script_dir/packer/install_packer.sh" || true
  run_installer Python bash "$script_dir/python/install_python.sh" || true
  run_installer Terraform bash "$script_dir/terraform/install_terraform.sh" || true
  run_installer eksctl bash "$script_dir/eksctl/install_eksctl.sh" || true

  if [[ "$docker_installed" == true ]]; then
    run_installer Minikube bash "$script_dir/minikube/install_minikube.sh" --install-only || true
  else
    skipped_tools+=(Minikube)
    printf '\nSkipping Minikube because Docker did not install successfully.\n' >&2
  fi

  printf '\nInstall-all summary:\n'
  if ((${#installed_tools[@]})); then
    printf 'Installed: %s\n' "${installed_tools[*]}"
  else
    printf 'Installed: none\n'
  fi

  if ((${#failed_tools[@]})); then
    printf 'Failed: %s\n' "${failed_tools[*]}" >&2
  else
    printf 'Failed: none\n'
  fi

  if ((${#skipped_tools[@]})); then
    printf 'Skipped: %s\n' "${skipped_tools[*]}" >&2
  else
    printf 'Skipped: none\n'
  fi

  if ((${#failed_tools[@]} == 0 && ${#skipped_tools[@]} == 0)); then
    printf 'All tools installed. Log out and back in before using Docker without sudo or starting Minikube.\n'
    return 0
  fi

  printf 'Some tools were not installed; successful installations were kept.\n' >&2
  return 1
}

show_menu() {
  local accent='' heading='' muted='' reset=''
  if [[ -t 1 ]]; then
    accent=$'\033[36m'
    heading=$'\033[1;37m'
    muted=$'\033[90m'
    reset=$'\033[0m'
  fi

  printf '\n%s============================================================%s\n' "$accent" "$reset"
  printf '%s  DEVOPS TOOLKIT%s  %sInstall, configure, or remove tools%s\n' \
    "$heading" "$reset" "$muted" "$reset"
  printf '%s============================================================%s\n' "$accent" "$reset"
  printf '\n%sSETUP%s\n' "$heading" "$reset"
  printf '  1   Install all tools\n'
  printf '  2   Docker\n'
  printf '  3   Minikube\n'
  printf '  4   AWS CLI\n'
  printf '  5   Go\n'
  printf '  6   Helm\n'
  printf '  7   Node.js (choose listed LTS version)\n'
  printf '  8   Java (choose listed package version)\n'
  printf '  9   kubectl\n'
  printf ' 10   Maven\n'
  printf ' 11   Python 3\n'
  printf ' 12   Terraform\n'
  printf ' 13   Git\n'
  printf ' 14   jq and yq\n'
  printf ' 15   Ansible\n'
  printf ' 16   Packer\n'
  printf ' 17   eksctl\n'
  printf ' 18   kubectx and kubens\n'
  printf ' 19   Ubuntu Essentials\n'
  printf '\n%sPREFERENCES%s\n' "$heading" "$reset"
  printf ' 20   Kali-inspired Bash and editor colors\n'
  printf '\n%sMAINTENANCE%s\n' "$heading" "$reset"
  printf ' 21   Uninstall a tool\n'
  printf '\n%s  q   Quit%s\n' "$muted" "$reset"
}

while true; do
  show_menu

  if ! read -r -p $'\n  Select an option [1-21/q]: ' choice; then
    printf '\nNo selection received; exiting.\n'
    exit 0
  fi

  case "$choice" in
    1)
      install_all_tools || true
      ;;
    2)
      bash "$script_dir/docker/install_docker.sh"
      ;;
    3)
      bash "$script_dir/minikube/install_minikube.sh"
      ;;
    4)
      bash "$script_dir/aws_cli/install_aws_cli.sh"
      ;;
    5)
      bash "$script_dir/go/install_go.sh"
      ;;
    6)
      bash "$script_dir/helm/install_helm.sh"
      ;;
    7)
      bash "$script_dir/node/install_node.sh"
      ;;
    8)
      bash "$script_dir/java/install_java.sh"
      ;;
    9)
      bash "$script_dir/kubectl/install_kubectl.sh"
      ;;
    10)
      bash "$script_dir/maven/install_maven.sh"
      ;;
    11)
      bash "$script_dir/python/install_python.sh"
      ;;
    12)
      bash "$script_dir/terraform/install_terraform.sh"
      ;;
    13)
      bash "$script_dir/git/install_git.sh"
      ;;
    14)
      bash "$script_dir/jq_yq/install_jq_yq.sh"
      ;;
    15)
      bash "$script_dir/ansible/install_ansible.sh"
      ;;
    16)
      bash "$script_dir/packer/install_packer.sh"
      ;;
    17)
      bash "$script_dir/eksctl/install_eksctl.sh"
      ;;
    18)
      bash "$script_dir/kubectx/install_kubectx.sh"
      ;;
    19)
      bash "$script_dir/common_tools/install_common_tools.sh"
      ;;
    20)
      bash "$script_dir/terminal_theme/install_terminal_theme.sh"
      ;;
    21)
      bash "$script_dir/uninstall.sh"
      ;;
    q|Q)
      exit 0
      ;;
    *)
      printf 'Invalid option. Choose 1-21, or q.\n' >&2
      ;;
  esac

  printf '\n'
done
