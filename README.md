# devops-tools

## Ubuntu installer

Run the menu from the repository root:

```bash
bash install.sh
```

Choose option `21` to remove a tool, or run the uninstaller directly:

```bash
bash uninstall.sh
```

The uninstaller asks for confirmation and preserves tool data by default,
including Docker images and volumes, Minikube clusters, and AWS CLI credentials.
It also keeps Ubuntu's system Python; it only removes pip and venv packages.

Choose an option to install Docker, Minikube, AWS CLI, Go, Helm, Java,
Node.js, kubectl, Maven, Python 3, Terraform, Git, jq/yq, Ansible, Packer,
eksctl, kubectx/kubens, or Ubuntu Essentials. The Kali-inspired Bash theme is a
separate option because it updates your `~/.bashrc` and sets Bash as your default
login shell automatically. Log out and back in for the shell change to take effect.
Node.js lists the latest patch for the three newest
LTS lines; Java lists OpenJDK package versions available from the configured
Ubuntu repositories. Select a listed version in either installer.
Minikube uses Docker as its driver, so install Docker first,
log out and back in for Docker group membership to take effect, then run the
menu again and choose Minikube. Its installer downloads the binary and starts
a cluster.

Choose option `1` to install all tools. This installs the Minikube binary but
does not start a cluster because Docker group membership needs a new login
session. Log out and back in, then choose Minikube from the menu to start it.

The installers require Ubuntu and internet access, but do not pin a specific
Ubuntu release. Package availability depends on the selected release. Git,
jq/yq, Ansible, Go, Java, Maven, Python, and kubectx/kubens use Ubuntu APT
packages. Helm, Packer, and Terraform use their official APT repositories.
AWS CLI, kubectl, Minikube, and eksctl use official downloads.
Node.js versions are downloaded from the official Node.js archive and
checksum-verified.

Ubuntu Essentials installs common download, build, data, and troubleshooting
packages such as `curl`, `wget`, `build-essential`, `jq`, `dnsutils`, and `tmux`.
Its uninstaller leaves shared prerequisites such as `curl`, `gnupg`, `unzip`,
and `jq` in place for the other installers.

The terminal theme installs Bash completion, Vim, and Nano. It adds a colored
Bash prompt and file listings, Bash tab completion, and syntax colors in Vim and
Nano. The installer sets Bash as your default login shell. Log out and back in
to use the updated prompt and completion.
