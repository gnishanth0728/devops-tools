# devops-tools

## Ubuntu installer

Run the menu from the repository root:

```bash
bash install.sh
```

Choose option `29` to remove a tool, or run the uninstaller directly:

```bash
bash uninstall.sh
```

The uninstaller asks for confirmation and preserves tool data by default,
including Docker images and volumes, Minikube clusters, and AWS CLI credentials.
It also keeps Jenkins and SonarQube data, Ubuntu's system Python, and shared
prerequisites unless explicitly noted by a tool-specific option.

Choose an option to install Docker, Minikube, AWS CLI, Go, Helm, Java,
Node.js/npm, kubectl, Maven, Python, Terraform, Git, jq/yq, Ansible, Packer,
eksctl, kubectx/kubens, Ubuntu Essentials, Ant, Gradle, Sphinx, Bazel, or
networking/DNS diagnostics, Jenkins, or SonarQube. The Zsh + Oh My Zsh + Powerline theme is a separate
option. It backs up existing shell/editor configs before updating Zsh, tmux,
Vim, and Nano settings, and sets Zsh as the default login shell. Log out and
back in for the shell change to take effect.
Node.js lists the latest patch for the three newest LTS lines. Go, Helm,
Minikube, Ant, Gradle, Bazel, and Sphinx list recent stable releases. npm lists
recent releases with their required Node.js versions; npm is installed after
Node.js and removed with it. Java lists available OpenJDK package versions.
Python lists APT-available interpreter versions with matching `venv` support.
Sphinx is filtered for the active system Python version. Select a listed
version in each installer.
Jenkins lists available LTS packages from its signed APT repository; SonarQube
lists stable releases from the official release feed and verifies the selected
archive checksum. Both require Java 21. SonarQube needs at least 4 GiB RAM to
start and recommends 8 GiB for production; its embedded database is for
evaluation only, so use PostgreSQL for production.
Jenkins listens on port 8080 and SonarQube on port 9000. The EC2 security group
is not changed; restrict access to trusted addresses and use TLS/reverse
proxying before exposing either service publicly.
Minikube uses Docker as its driver, so install Docker first,
log out and back in for Docker group membership to take effect, then run the
menu again and choose Minikube. Its installer downloads the binary and starts
a cluster.

Choose option `1` to install all tools. This installs the Minikube binary but
does not start a cluster because Docker group membership needs a new login
session. Log out and back in, then choose Minikube from the menu to start it.

The installers require Ubuntu and internet access, but do not pin a specific
Ubuntu release. Package availability depends on the selected release. Git,
jq/yq, Ansible, Java, Python interpreters/venv, Maven, kubectx/kubens, and
networking/DNS diagnostics use Ubuntu APT packages. Packer and Terraform use
their official APT repositories. Go, Node.js, Helm, Minikube, Ant, Gradle,
Sphinx, Bazel, and eksctl use their official release sources; archive-based
installers verify release checksums.

Ubuntu Essentials installs common download, build, data, and troubleshooting
packages such as `curl`, `wget`, `build-essential`, `jq`, `dnsutils`, and `tmux`.
Its uninstaller leaves shared prerequisites such as `curl`, `gnupg`, `unzip`,
and `jq` in place for the other installers.

The terminal theme installs Zsh, Oh My Zsh, Powerline, tmux, Vim, Nano,
`zsh-autosuggestions`, and `zsh-syntax-highlighting`. It backs up existing
`~/.bashrc`, Starship config when present, and shell/editor configs before
editing. Its Powerline prompt shows user, host, directory, Git branch/dirty
state, every command's exit code, system load, uptime, date, and time. The dark
blue/cyan theme uses green/yellow/red accents; `dircolors` distinguishes
directories, executables, and file extensions. tmux uses Powerline status
segments and dark panes.

MesloLGS Nerd Font Mono regular, bold, italic, and bold-italic files are downloaded
from pinned Nerd Fonts v3.5.1 URLs and SHA-256 verified into the user's font
directory. Select `MesloLGS Nerd Font Mono` in the terminal profile and use a dark
terminal profile. With VS Code Remote, install/select the font on the local
computer running VS Code too; remote fonts alone do not control client rendering.

Python installs the selected interpreter and its matching `venv` package. Create
a project environment with the displayed `python3.x -m venv .venv` command.
Networking/DNS diagnostics installs tools such as `dig`, `ip`, `ping`,
`traceroute`, `mtr`, `nc`, `tcpdump`, and `whois`; it does not install network
scanners.
