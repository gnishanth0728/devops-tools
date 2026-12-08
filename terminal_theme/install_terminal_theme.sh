#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../lib/installer_common.sh"
require_ubuntu

backup_root="$HOME/.local/backups/devops-tools"
install -d -m 0700 "$backup_root"
backup_dir="$(mktemp -d "$backup_root/terminal-theme.XXXXXX")"

backup_config() {
  local source_file="$1"
  local backup_name="$2"

  if [[ -f "$source_file" ]]; then
    cp -p -- "$source_file" "$backup_dir/$backup_name"
    printf '%s\n' "$source_file" >> "$backup_dir/manifest"
  fi
}

starship_config="${XDG_CONFIG_HOME:-$HOME/.config}/starship.toml"
backup_config "$HOME/.bashrc" bashrc
backup_config "$starship_config" starship.toml
if [[ -n "${STARSHIP_CONFIG:-}" && "$STARSHIP_CONFIG" != "$starship_config" ]]; then
  backup_config "$STARSHIP_CONFIG" starship-custom.toml
fi
backup_config "$HOME/.zshrc" zshrc
backup_config "$HOME/.tmux.conf" tmux.conf
backup_config "$HOME/.vimrc" vimrc
backup_config "$HOME/.nanorc" nanorc
backup_config "$HOME/.oh-my-zsh/custom/colors.zsh" oh-my-zsh-colors.zsh

printf 'Configuration backups saved in %s\n' "$backup_dir"

state_dir="$HOME/.local/state/devops-tools/terminal-theme"
install -d -m 0700 "$state_dir"
current_shell="$(getent passwd "$USER" | cut -d: -f7)"
if [[ ! -f "$state_dir/original-shell" ]]; then
  printf '%s\n' "$current_shell" > "$state_dir/original-shell"
fi

packages=(ca-certificates curl zsh git jq unzip fontconfig powerline fonts-powerline tmux vim nano)
new_packages=()
for package in "${packages[@]}"; do
  if ! dpkg-query -W -f='${db:Status-Status}\n' "$package" 2>/dev/null | grep -qx 'installed'; then
    new_packages+=("$package")
  fi
done

apt_install "${packages[@]}"

if ((${#new_packages[@]})); then
  package_state="$state_dir/installed-packages"
  for package in "${new_packages[@]}"; do
    if ! grep -Fqx "$package" "$package_state" 2>/dev/null; then
      printf '%s\n' "$package" >> "$package_state"
    fi
  done
fi

bash "$script_dir/install_oh_my_posh.sh"

oh_my_zsh="$HOME/.oh-my-zsh"
if [[ -f "$oh_my_zsh/oh-my-zsh.sh" ]]; then
  printf 'Using existing Oh My Zsh installation at %s.\n' "$oh_my_zsh"
elif [[ -e "$oh_my_zsh" ]]; then
  printf '%s exists but is not an Oh My Zsh installation; refusing to overwrite it.\n' "$oh_my_zsh" >&2
  exit 1
else
  oh_my_zsh_stage="$(mktemp -d "$HOME/.oh-my-zsh.XXXXXX")"
  if ! git clone --depth=1 https://github.com/ohmyzsh/ohmyzsh.git "$oh_my_zsh_stage"; then
    rm -rf -- "$oh_my_zsh_stage"
    exit 1
  fi
  mv -- "$oh_my_zsh_stage" "$oh_my_zsh"
  : > "$state_dir/created-oh-my-zsh"
fi

zsh_custom="$oh_my_zsh/custom"
install -d -m 0755 "$zsh_custom/plugins"
install_zsh_plugin() {
  local plugin_name="$1"
  local plugin_repo="$2"
  local plugin_dir="$zsh_custom/plugins/$plugin_name"
  local entrypoint="$plugin_dir/$plugin_name.plugin.zsh"

  if [[ -f "$entrypoint" ]]; then
    printf 'Using existing Oh My Zsh plugin: %s\n' "$plugin_name"
    return 0
  fi
  if [[ -e "$plugin_dir" ]]; then
    printf 'Plugin directory exists but has no expected entrypoint: %s\n' "$plugin_dir" >&2
    return 1
  fi

  local plugin_stage
  plugin_stage="$(mktemp -d "$zsh_custom/plugins/.${plugin_name}.XXXXXX")"
  if ! git clone --depth=1 "$plugin_repo" "$plugin_stage"; then
    rm -rf -- "$plugin_stage"
    return 1
  fi
  if [[ ! -f "$plugin_stage/$plugin_name.plugin.zsh" ]]; then
    printf 'Downloaded plugin %s is missing its Oh My Zsh entrypoint.\n' "$plugin_name" >&2
    rm -rf -- "$plugin_stage"
    return 1
  fi
  mv -- "$plugin_stage" "$plugin_dir"
  : > "$state_dir/created-plugin-$plugin_name"
}

install_zsh_plugin zsh-autosuggestions https://github.com/zsh-users/zsh-autosuggestions.git
install_zsh_plugin zsh-syntax-highlighting https://github.com/zsh-users/zsh-syntax-highlighting.git

colors_config="$zsh_custom/colors.zsh"
colors_start_marker='# >>> devops-tools autosuggestion colors >>>'
colors_end_marker='# <<< devops-tools autosuggestion colors <<<'
if [[ ! -f "$colors_config" ]]; then
  : > "$colors_config"
  : > "$state_dir/created-colors-config"
fi
if ! grep -Fqx "$colors_start_marker" "$colors_config" 2>/dev/null; then
  {
    printf '\n%s\n' "$colors_start_marker"
    printf '%s\n' "ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=240'"
    printf '%s\n' "$colors_end_marker"
  } >> "$colors_config"
fi

powerline_config_dir="$HOME/.local/share/devops-tools/powerline-config"
if [[ -e "$powerline_config_dir" && ! -f "$state_dir/created-powerline-config" ]]; then
  printf 'Powerline config path already exists and is not managed by this installer: %s\n' "$powerline_config_dir" >&2
  exit 1
fi
if [[ ! -e "$powerline_config_dir" ]]; then
  install -d -m 0755 "$HOME/.local/share/devops-tools"
  powerline_config_stage="$(mktemp -d "$HOME/.local/share/devops-tools/powerline-config.XXXXXX")"
  cp -a "$script_dir/powerline_config/." "$powerline_config_stage/"
  mv -- "$powerline_config_stage" "$powerline_config_dir"
  : > "$state_dir/created-powerline-config"
else
  cp -an "$script_dir/powerline_config/." "$powerline_config_dir/"
fi

font_dir="$HOME/.local/share/fonts/MesloLGS-NF"
if [[ -d "$font_dir" ]]; then
  if [[ ! -f "$font_dir/MesloLGSNerdFont-Regular.ttf" && ! -f "$font_dir/MesloLGSNerdFontMono-Regular.ttf" ]]; then
    printf 'The existing font directory contains no MesloLGS Nerd Font regular style: %s\n' "$font_dir" >&2
    exit 1
  fi
  printf 'Using existing Meslo font directory: %s\n' "$font_dir"
else
  font_work_dir="$(mktemp -d)"
  trap 'rm -rf "$font_work_dir"' EXIT
  font_stage="$font_work_dir/MesloLGS-NF"
  install -d -m 0755 "$font_stage"
  font_version=v3.5.1
  font_base_url="https://raw.githubusercontent.com/ryanoasis/nerd-fonts/${font_version}/patched-fonts/Meslo/S"
  font_styles=(Regular Bold Italic BoldItalic)
  for font_style in "${font_styles[@]}"; do
    font_name="MesloLGSNerdFont-${font_style}.ttf"
    case "$font_style" in
      Regular)
        font_checksum=f3148b1e05c1dcf86785020d1d144524b9458deaab17505b88ecfe1694543214
        ;;
      Bold)
        font_checksum=63ff060fbe6db68ee719137640217f28da72fb1b78c1c41f254451f3fca1f236
        ;;
      Italic)
        font_checksum=998207ee63e0d2cd1490616f08a1bbfe217bd4ecf94060119048ab1e932d45bf
        ;;
      BoldItalic)
        font_checksum=cb2a9fcbc8cbd587378035a46c0dac2c9490946b67b4ab91b3230559b5cc74e9
        ;;
    esac
    curl -fL "$font_base_url/$font_name" -o "$font_work_dir/$font_name"
    printf '%s  %s\n' "$font_checksum" "$font_work_dir/$font_name" |
      sha256sum --check --status
    install -m 0644 "$font_work_dir/$font_name" "$font_stage/$font_name"
  done
  install -d -m 0755 "${font_dir%/*}"
  : > "$state_dir/created-meslo-fonts"
  mv -- "$font_stage" "$font_dir"
  fc-cache -f "$font_dir"
fi

zshrc="$HOME/.zshrc"
zsh_start_marker='# >>> devops-tools Zsh/Powerline theme >>>'
zsh_end_marker='# <<< devops-tools Zsh/Powerline theme <<<'
if [[ -f "$zshrc" ]] && grep -Fqx "$zsh_start_marker" "$zshrc"; then
  zshrc_target="$(readlink -f -- "$zshrc")"
  zshrc_stage="$(mktemp "${zshrc_target}.XXXXXX")"
  if ! awk -v start="$zsh_start_marker" -v end="$zsh_end_marker" '
    $0 == start { if (inside || seen) exit 1; inside=1; seen=1 }
    inside && $0 == "source /usr/share/powerline/bindings/zsh/powerline.zsh" { next }
    { print }
    $0 == end { if (!inside) exit 1; inside=0; closed=1 }
    END { if (inside || !closed) exit 1 }
  ' "$zshrc_target" > "$zshrc_stage"; then
    rm -f -- "$zshrc_stage"
    printf 'Cannot update the managed Zsh block safely; check its markers in %s.\n' "$zshrc" >&2
    exit 1
  fi
  chmod --reference="$zshrc_target" "$zshrc_stage"
  mv -- "$zshrc_stage" "$zshrc_target"
fi
if ! grep -Fqx "$zsh_start_marker" "$zshrc" 2>/dev/null; then
  {
    printf '\n%s\n' "$zsh_start_marker"
    printf '%s\n' 'export ZSH="$HOME/.oh-my-zsh"'
    printf '%s\n' 'ZSH_THEME="robbyrussell"'
    printf '%s\n' 'plugins=(git zsh-autosuggestions zsh-syntax-highlighting)'
    printf '%s\n' "ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=240'"
    printf '%s\n' 'export POWERLINE_CONFIG_PATHS="$HOME/.local/share/devops-tools/powerline-config:/usr/share/powerline/config_files"'
    printf '%s\n' 'export PYTHONPATH="$HOME/.local/share/devops-tools/powerline-config/python${PYTHONPATH:+:$PYTHONPATH}"'
    printf '%s\n' 'source "$ZSH/oh-my-zsh.sh"'
    printf '%s\n' "alias ls='ls --color=auto'"
    printf '%s\n' "alias ll='ls -alF --color=auto'"
    printf '%s\n' "alias grep='grep --color=auto'"
    printf '%s\n' 'eval "$(dircolors -b)"'
    printf '%s\n' 'powerline-daemon -q'
    printf '%s\n' "$zsh_end_marker"
  } >> "$zshrc"
fi

posh_start_marker='# >>> devops-tools Oh My Posh >>>'
posh_end_marker='# <<< devops-tools Oh My Posh <<<'
if ! grep -Fqx "$posh_start_marker" "$zshrc"; then
  {
    printf '\n%s\n' "$posh_start_marker"
    printf '%s\n' 'if [[ -x "$HOME/.local/share/devops-tools/oh-my-posh/oh-my-posh" && -r "$HOME/.local/share/devops-tools/oh-my-posh/kali.omp.json" ]]; then'
    printf '%s\n' '  eval "$("$HOME/.local/share/devops-tools/oh-my-posh/oh-my-posh" init zsh --config "$HOME/.local/share/devops-tools/oh-my-posh/kali.omp.json")"'
    printf '%s\n' 'fi'
    printf '%s\n' "$posh_end_marker"
  } >> "$zshrc"
fi

tmux_conf="$HOME/.tmux.conf"
tmux_start_marker='# >>> devops-tools Powerline tmux >>>'
tmux_end_marker='# <<< devops-tools Powerline tmux <<<'
if ! grep -Fqx "$tmux_start_marker" "$tmux_conf" 2>/dev/null; then
  {
    printf '\n%s\n' "$tmux_start_marker"
    printf 'set-environment -g POWERLINE_CONFIG_PATHS "%s:/usr/share/powerline/config_files"\n' "$powerline_config_dir"
    printf 'set-environment -g PYTHONPATH "%s/python"\n' "$powerline_config_dir"
    printf '%s\n' 'set -g default-terminal "screen-256color"'
    printf '%s\n' 'set -g base-index 1'
    printf '%s\n' 'setw -g pane-base-index 1'
    printf '%s\n' 'set -g pane-border-style "fg=colour235"'
    printf '%s\n' 'set -g pane-active-border-style "fg=colour45"'
    printf '%s\n' 'set -g message-style "bg=colour235,fg=colour166"'
    printf '%s\n' 'set -g display-panes-active-colour colour33'
    printf '%s\n' 'set -g display-panes-colour colour166'
    printf '%s\n' 'set -g status-interval 2'
    printf '%s\n' 'set -g window-style "bg=colour234"'
    printf '%s\n' 'set -g window-active-style "bg=colour234"'
    printf '%s\n' 'run-shell -b "powerline-daemon -q"'
    printf '%s\n' 'source-file /usr/share/powerline/bindings/tmux/powerline.conf'
    printf '%s\n' "$tmux_end_marker"
  } >> "$tmux_conf"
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

printf 'Oh My Zsh and the Oh My Posh Kali prompt configured in %s.\n' "$zshrc"
printf 'Powerline tmux integration configured in %s.\n' "$tmux_conf"
printf 'MesloLGS Nerd Font is available in %s.\n' "$font_dir"
printf 'Vim and Nano syntax colors configured in %s and %s.\n' "$vimrc" "$nanorc"
zsh_path="$(command -v zsh)"
if ! grep -Fxq "$zsh_path" /etc/shells; then
  printf 'Zsh is not listed in /etc/shells; cannot set it as the default login shell.\n' >&2
  exit 1
fi

if [[ "$current_shell" != "$zsh_path" ]]; then
  sudo chsh -s "$zsh_path" "$USER"
  printf 'Zsh is now your default login shell. Log out and back in to start using it.\n'
else
  printf 'Zsh is already your default login shell.\n'
fi

printf 'Select MesloLGS Nerd Font in your terminal profile. If using VS Code Remote, install the font on the local VS Code host too.\n'
