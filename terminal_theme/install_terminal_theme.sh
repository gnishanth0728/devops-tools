#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

apt_install bash bash-completion vim nano

user_bashrc="$HOME/.bashrc"
bash_start_marker='# >>> devops-tools terminal theme >>>'
bash_end_marker='# <<< devops-tools terminal theme <<<'

if ! grep -Fqx "$bash_start_marker" "$user_bashrc" 2>/dev/null; then
  {
    printf '\n%s\n' "$bash_start_marker"
    printf '%s\n' 'if [[ -t 1 ]]; then'
    printf '%s\n' "  PS1='\\[\\e[1;36m\\]\\u@\\h\\[\\e[0m\\]:\\[\\e[1;34m\\]\\w\\[\\e[0m\\]\\$ '"
    printf '%s\n' 'fi'
    printf '%s\n' 'eval "$(dircolors -b)"'
    printf '%s\n' "alias ls='ls --color=auto'"
    printf '%s\n' "alias ll='ls -alF --color=auto'"
    printf '%s\n' "alias grep='grep --color=auto'"
    printf '%s\n' 'if [[ -r /usr/share/bash-completion/bash_completion ]]; then'
    printf '%s\n' '  source /usr/share/bash-completion/bash_completion'
    printf '%s\n' 'fi'
    printf '%s\n' "$bash_end_marker"
  } >> "$user_bashrc"
fi

vimrc="$HOME/.vimrc"
vim_start_marker='" >>> devops-tools Vim colors >>>'
vim_end_marker='" <<< devops-tools Vim colors <<<'
if ! grep -Fqx "$vim_start_marker" "$vimrc" 2>/dev/null; then
  {
    printf '\n%s\n' "$vim_start_marker"
    printf '%s\n' 'syntax on'
    printf '%s\n' 'filetype plugin indent on'
    printf '%s\n' 'set background=dark'
    printf '%s\n' 'colorscheme desert'
    printf '%s\n' "$vim_end_marker"
  } >> "$vimrc"
fi

nanorc="$HOME/.nanorc"
nano_start_marker='## >>> devops-tools Nano colors >>>'
nano_end_marker='## <<< devops-tools Nano colors <<<'
if ! grep -Fqx "$nano_start_marker" "$nanorc" 2>/dev/null; then
  {
    printf '\n%s\n' "$nano_start_marker"
    printf '%s\n' 'include "/usr/share/nano/*.nan"'
    printf '%s\n' "$nano_end_marker"
  } >> "$nanorc"
fi

printf 'Kali-inspired Bash theme configured in %s.\n' "$user_bashrc"
printf 'Vim and Nano syntax colors configured in %s and %s.\n' "$vimrc" "$nanorc"
bash_path="$(command -v bash)"
if ! grep -Fxq "$bash_path" /etc/shells; then
  printf 'Bash is not listed in /etc/shells; cannot set it as the default login shell.\n' >&2
  exit 1
fi

current_shell="$(getent passwd "$USER" | cut -d: -f7)"
if [[ "$current_shell" != "$bash_path" ]]; then
  sudo chsh -s "$bash_path" "$USER"
  printf 'Bash is now your default login shell. Log out and back in to start using it.\n'
else
  printf 'Bash is already your default login shell.\n'
fi
