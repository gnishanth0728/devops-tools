#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

apt_install zsh zsh-autosuggestions vim nano

zshrc="$HOME/.zshrc"
start_marker='# >>> devops-tools terminal theme >>>'
end_marker='# <<< devops-tools terminal theme <<<'

if ! grep -Fqx "$start_marker" "$zshrc" 2>/dev/null; then
  {
    printf '\n%s\n' "$start_marker"
    printf '%s\n' 'autoload -Uz colors && colors'
    printf '%s\n' "PROMPT='%F{cyan}%n@%m%f:%F{blue}%~%f %# '"
    printf '%s\n' 'eval "$(dircolors -b)"'
    printf '%s\n' "alias ls='ls --color=auto'"
    printf '%s\n' "alias ll='ls -alF --color=auto'"
    printf '%s\n' "alias grep='grep --color=auto'"
    printf '%s\n' "ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=8'"
    printf '%s\n' 'if [[ -r /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]]; then'
    printf '%s\n' '  source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh'
    printf '%s\n' 'fi'
    printf '%s\n' "$end_marker"
  } >> "$zshrc"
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

printf 'Kali-inspired Zsh theme configured in %s.\n' "$zshrc"
printf 'Vim and Nano syntax colors configured in %s and %s.\n' "$vimrc" "$nanorc"
if [[ -t 0 ]]; then
  read -r -p 'Set Zsh as your default login shell? [y/N]: ' change_shell
  if [[ "$change_shell" =~ ^[Yy]([Ee][Ss])?$ ]]; then
    zsh_path="$(command -v zsh)"
    if grep -Fxq "$zsh_path" /etc/shells; then
      sudo chsh -s "$zsh_path" "$USER"
      printf 'Default shell changed. Start a new login session to use it.\n'
    else
      printf 'Zsh is not listed in /etc/shells; leaving your default shell unchanged.\n' >&2
    fi
  fi
fi

printf 'Start Zsh with `zsh` to use the theme, colors, and autosuggestions.\n'