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
  local node_installed=false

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
  if run_installer 'Node.js' bash "$script_dir/node/install_node.sh"; then
    node_installed=true
  fi
  if [[ "$node_installed" == true ]]; then
    run_installer npm bash "$script_dir/npm/install_npm.sh" || true
  else
    skipped_tools+=(npm)
    printf '\nSkipping npm because Node.js did not install successfully.\n' >&2
  fi
  run_installer Java bash "$script_dir/java/install_java.sh" || true
  run_installer Jenkins bash "$script_dir/jenkins/install_jenkins.sh" || true
  run_installer SonarQube bash "$script_dir/sonarqube/install_sonarqube.sh" || true
  run_installer Ant bash "$script_dir/ant/install_ant.sh" || true
  run_installer Gradle bash "$script_dir/gradle/install_gradle.sh" || true
  run_installer Python bash "$script_dir/python/install_python.sh" || true
  run_installer Sphinx bash "$script_dir/sphinx/install_sphinx.sh" || true
  run_installer Bazel bash "$script_dir/bazel/install_bazel.sh" || true
  run_installer 'Networking/DNS tools' bash "$script_dir/networking_dns_tools/install_networking_dns_tools.sh" || true
  run_installer kubectl bash "$script_dir/kubectl/install_kubectl.sh" || true
  run_installer 'kubectx/kubens' bash "$script_dir/kubectx/install_kubectx.sh" || true
  run_installer Maven bash "$script_dir/maven/install_maven.sh" || true
  run_installer Packer bash "$script_dir/packer/install_packer.sh" || true
  run_installer Terraform bash "$script_dir/terraform/install_terraform.sh" || true
  run_installer eksctl bash "$script_dir/eksctl/install_eksctl.sh" || true
  run_installer 'Argo CD CLI' bash "$script_dir/argo_cd/install_argo_cd.sh" || true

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

menu_pair() {
  local accent="$1"
  local muted="$2"
  local reset="$3"
  local left_number="$4"
  local left_label="$5"
  local right_number="$6"
  local right_label="$7"

  printf '  %s[%2s]%s %-30s %s|%s %s[%2s]%s %s\n' \
    "$accent" "$left_number" "$reset" "$left_label" "$muted" "$reset" \
    "$accent" "$right_number" "$reset" "$right_label"
}

show_menu() {
  local accent='' heading='' muted='' reset='' rule
  rule="$(printf '%*s' 78 '' | tr ' ' '-')"
  if [[ -t 1 ]]; then
    accent=$'\033[36m'
    heading=$'\033[1;37m'
    muted=$'\033[90m'
    reset=$'\033[0m'
  fi

  printf '\n%s+%s+%s\n' "$accent" "$rule" "$reset"
  printf '%s| %-76s |%s\n' "$heading" 'DEVOPS TOOLKIT  Install, configure, or remove tools' "$reset"
  printf '%s+%s+%s\n' "$accent" "$rule" "$reset"
  printf '\n%s INSTALL%s\n' "$heading" "$reset"
  menu_pair "$heading" "$muted" "$reset" 1 'Install all tools' 2 'Docker'
  menu_pair "$accent" "$muted" "$reset" 3 'Minikube versions' 4 'AWS CLI'
  menu_pair "$accent" "$muted" "$reset" 5 'Go versions' 6 'Helm versions'
  menu_pair "$accent" "$muted" "$reset" 7 'Node.js LTS' 8 'Java versions'
  menu_pair "$accent" "$muted" "$reset" 9 'kubectl' 10 'Maven'
  menu_pair "$accent" "$muted" "$reset" 11 'Python + venv' 12 'Terraform'
  menu_pair "$accent" "$muted" "$reset" 13 'Git' 14 'jq and yq'
  menu_pair "$accent" "$muted" "$reset" 15 'Ansible' 16 'Packer'
  menu_pair "$accent" "$muted" "$reset" 17 'eksctl' 18 'kubectx and kubens'
  menu_pair "$accent" "$muted" "$reset" 19 'Ubuntu Essentials' 20 'npm versions'
  printf '\n%s PREFERENCES AND BUILDS%s\n' "$heading" "$reset"
  menu_pair "$accent" "$muted" "$reset" 21 'Zsh + Kali theme + tmux' 22 'Ant versions'
  menu_pair "$accent" "$muted" "$reset" 23 'Gradle versions' 24 'Sphinx versions'
  menu_pair "$accent" "$muted" "$reset" 25 'Bazel versions' 26 'Networking and DNS'
  menu_pair "$accent" "$muted" "$reset" 32 'Ubuntu / EC2 login banner' 33 'Kubeadm EC2 cluster'
  printf '\n%s CI AND CODE QUALITY%s\n' "$heading" "$reset"
  menu_pair "$accent" "$muted" "$reset" 27 'Jenkins LTS versions' 28 'SonarQube versions'
  menu_pair "$accent" "$muted" "$reset" 30 'Argo CD CLI versions' 31 'Deploy Argo CD to Minikube'
  printf '\n%s DATABASES AND MESSAGING%s\n' "$heading" "$reset"
  menu_pair "$accent" "$muted" "$reset" 34 'PostgreSQL VM' 35 'MySQL VM'
  menu_pair "$accent" "$muted" "$reset" 36 'RabbitMQ VM' 37 'Kafka VM'
  printf '\n%s MAINTENANCE%s\n' "$heading" "$reset"
  menu_pair "$accent" "$muted" "$reset" 29 'Uninstall a tool' q 'Quit'
  printf '%s+%s+%s\n' "$accent" "$rule" "$reset"
  printf '%sChoose a number, or q to exit.%s\n' "$muted" "$reset"
}

while true; do
  show_menu

  if ! read -r -p $'\n  Select an option [1-37/q]: ' choice; then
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
      bash "$script_dir/npm/install_npm.sh"
      ;;
    21)
      bash "$script_dir/terminal_theme/install_terminal_theme.sh"
      ;;
    22)
      bash "$script_dir/ant/install_ant.sh"
      ;;
    23)
      bash "$script_dir/gradle/install_gradle.sh"
      ;;
    24)
      bash "$script_dir/sphinx/install_sphinx.sh"
      ;;
    25)
      bash "$script_dir/bazel/install_bazel.sh"
      ;;
    26)
      bash "$script_dir/networking_dns_tools/install_networking_dns_tools.sh"
      ;;
    27)
      bash "$script_dir/jenkins/install_jenkins.sh"
      ;;
    28)
      bash "$script_dir/sonarqube/install_sonarqube.sh"
      ;;
    29)
      bash "$script_dir/uninstall.sh"
      ;;
    30)
      bash "$script_dir/argo_cd/install_argo_cd.sh"
      ;;
    31)
      bash "$script_dir/argo_cd/deploy_minikube.sh"
      ;;
    32)
      bash "$script_dir/system_info/install_system_info.sh"
      ;;
    33)
      bash "$script_dir/k8s_cluster/install_cluster.sh"
      ;;
    34)
      bash "$script_dir/postgresql/install_postgresql.sh"
      ;;
    35)
      bash "$script_dir/mysql/install_mysql.sh"
      ;;
    36)
      bash "$script_dir/rabbitmq/install_rabbitmq.sh"
      ;;
    37)
      bash "$script_dir/kafka/install_kafka.sh"
      ;;
    q|Q)
      exit 0
      ;;
    *)
      printf 'Invalid option. Choose 1-37, or q.\n' >&2
      ;;
  esac

  printf '\n'
done
