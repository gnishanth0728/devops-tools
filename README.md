# DevOps Tools

This repository helps you install and remove common DevOps tools on Ubuntu.
You need internet access and permission to use `sudo`. Available packages can
vary by Ubuntu version.

## Get Started

From the repository directory, run:

```bash
bash install.sh
```

Choose a tool from the menu and follow the prompts. Most installers let you
choose a version. Some package choices may downgrade a tool already installed.

Option `1` installs all the standard tools and asks for several versions. It
does not install the optional terminal theme, login banner, EC2 cluster, or
Argo CD server, PostgreSQL, MySQL, RabbitMQ, or Kafka. It installs Minikube but
does not start its cluster; see below.

## Available Tools

- **Containers and Kubernetes:** Docker, Minikube, kubectl, Helm,
  kubectx/kubens, eksctl, and the Argo CD CLI.
- **Cloud and automation:** AWS CLI, Terraform, Packer, and Ansible.
- **Languages and builds:** Go, Node.js, npm, Java, Maven, Python, Ant,
  Gradle, Bazel, and Sphinx.
- **Other tools:** Git, jq/yq, Jenkins, SonarQube, Ubuntu Essentials, and
  networking and DNS tools.

Ubuntu Essentials includes common tools such as `curl`, `wget`,
`build-essential`, `jq`, `dnsutils`, and `tmux`. The networking bundle includes
tools such as `dig`, `ip`, `ping`, `traceroute`, `mtr`, `nc`, `tcpdump`, and
`whois`; it does not install network scanners. Each bundle asks which packages
you want.

For container-based Jenkins, SonarQube, Artifactory, Nexus, Trivy, Prometheus,
Grafana, Portainer, PostgreSQL, MySQL, RabbitMQ, and Kafka setups, see the
[Docker Compose guide](docker_compose_installations/README.md).

For standalone PostgreSQL, MySQL, RabbitMQ, and Kafka on an Ubuntu VM, choose
menu options `34`-`37`. See the [VM installation guide](vm_installations/README.md)
for version selection, usage, and safety notes.

## Choosing Versions

The menu shows available versions for each tool. Node.js offers the latest
patch release for the three newest LTS versions. npm shows its required Node.js
version and is installed after Node.js. Python uses pyenv, and Sphinx versions
are filtered for the active system Python.

Some tools use Ubuntu packages or official package repositories; others use
official release downloads. Available package repositories may offer only one
version. Downloaded archives are checked against their release checksums.
Docker offers matching Engine and CLI versions; its containerd and plugins use
repository defaults. Installer dependencies also use their configured defaults.

## Minikube

Minikube runs a local Kubernetes cluster using Docker. Install Docker first,
then log out and back in so your user can use Docker without `sudo`. Choose
Minikube from the menu to install it and start the cluster.

If you chose **Install all**, log out and back in after installation, then
choose Minikube from the menu to start its cluster.

## Argo CD

Option `30` installs the Argo CD command-line tool only; it does not install
Argo CD on a cluster. Option `31` installs Argo CD on a running Minikube
cluster. It requires `minikube`, `kubectl`, and `git`.

Start Minikube with `minikube start`, then choose option `31`. The installer
prints commands to access the UI and read the initial admin password. Keep the
password private. On a remote EC2 instance, use SSH port forwarding to reach
the UI from your computer. The default Minikube profile is `minikube`; set
`MINIKUBE_PROFILE` to use another profile.

## Kubernetes on EC2

Option `33` prepares a fresh Ubuntu EC2 instance as a Kubernetes control plane
or worker. It uses kubeadm, containerd, and Calico. Run it on each instance and
choose the same Kubernetes version on every node. This creates one control
plane, so it is not highly available. The installer does not create EC2
instances or change AWS security groups, and it has not been tested end to end
on EC2.

Disable swap permanently before setup. Choose non-overlapping VPC, pod, and
service network ranges, including any connected networks. Existing Kubernetes
state is rejected; existing containerd configuration is kept and must already
have CRI and systemd cgroups enabled. Configure private security-group rules
for TCP `6443` and `10250` and UDP `4789` as described in the cluster guide.

For setup, secure worker joining, and example commands, see the
[Kubernetes cluster guide](k8s_cluster/README.md).

## Jenkins and SonarQube

Jenkins and SonarQube require Java 21. Jenkins listens on port `8080` and
SonarQube on port `9000`. The installers do not change EC2 security groups.
Limit access to trusted addresses and use TLS and a reverse proxy before
making either service public.

SonarQube may not start or may run out of memory with less than 4 GiB of usable
RAM; production may need at least 8 GiB. Its built-in database is for
evaluation only. Use PostgreSQL for production.

## Terminal Theme and Login Banner

Option `21` sets up Zsh, Oh My Zsh, Oh My Posh, Powerline, tmux, Vim, Nano,
and Zsh plugins. It backs up existing shell and editor settings before changing
them and sets Zsh as your login shell. Log out and back in to use it. The Kali
prompt shows your user, host, directory, Git branch, and command status; tmux
shows additional system information.

The theme installs MesloLGS Nerd Font from pinned, checksum-verified downloads.
Select `MesloLGS Nerd Font` and a dark profile in your terminal. For VS Code
Remote, install and select the font on the computer running VS Code too.

Option `32` adds an Ubuntu/EC2 login banner with system health and IP details.
It also shows EC2 instance details when IMDSv2 is available. Preview it with:

```bash
bash system_info/show_system_info.sh
```

The banner appears when PAM MOTD is enabled and may appear alongside Ubuntu's
existing information. Use uninstaller option `28` to remove it; modified banner
files are preserved.

## Python

Python versions are built under `${PYENV_ROOT:-~/.pyenv}` with `venv` support.
This leaves Ubuntu's system Python and default Python selection unchanged.
Building takes time and disk space. Use the interpreter path printed by the
installer to create a project environment.

## Remove Tools

Choose option `29` in the installer menu or run:

```bash
bash uninstall.sh
```

The uninstaller asks for confirmation. By default, it keeps tool data such as
Docker images and volumes, Minikube clusters, AWS CLI credentials, and Jenkins
and SonarQube data. It also keeps Ubuntu's system Python and shared dependencies
unless a tool-specific option says otherwise. Removing the Argo CD CLI does not
remove Argo CD resources from a cluster.
