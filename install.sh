#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"

link_config() {
  local relative_path="$1"
  local target_path="${2:-$relative_path}"
  local name="${relative_path##*/}"
  local source_dir="$script_dir/home/$relative_path"
  local target_dir="$HOME/$target_path"
  local backup_dir="$target_dir.bk"
  local backup_created=false

  if [[ ! -e "$source_dir" ]]; then
    echo "error: $name config not found at $source_dir" >&2
    return 1
  fi

  mkdir -p "$(dirname -- "$target_dir")"

  if [[ -L "$target_dir" && "$target_dir" -ef "$source_dir" ]]; then
    echo "$name config already linked to $target_dir"
    return
  fi

  if [[ -e "$target_dir" || -L "$target_dir" ]]; then
    if [[ -e "$backup_dir" || -L "$backup_dir" ]]; then
      echo "error: backup already exists at $backup_dir" >&2
      return 1
    fi

    mv "$target_dir" "$backup_dir"
    backup_created=true
  fi

  ln -s "$source_dir" "$target_dir"
  echo "$name config linked to $target_dir"

  if [[ "$backup_created" == true ]]; then
    echo "Backup created at $backup_dir"
  fi
}

is_macos() {
  [[ "$OSTYPE" == darwin* ]]
}

link_config .config/nvim
link_config .config/starship.toml
link_config .config/zsh
link_config .config/worktrunk
link_config .config/yazi
link_config .config/gh-dash
link_config .local/bin
link_config .zshenv
link_config .zprofile
link_config .hushlogin
link_config .gitconfig
link_config .claude
link_config .agents
link_config .agents/skills .claude/skills

if is_macos; then
  link_config .config/ghostty
  link_config .config/rex
  link_config .aerospace.toml
  link_config .gitconfig.darwin .gitconfig.os
fi

# LaunchAgents are copied rather than symlinked: launchd doesn't reliably
# load symlinked plists at login.
install_launch_agent() {
  local name="$1"
  local source_path="$script_dir/home/Library/LaunchAgents/$name.plist"
  local target_path="$HOME/Library/LaunchAgents/$name.plist"
  local domain="gui/$(id -u)"

  is_macos || return 0

  if [[ -f "$target_path" ]] && cmp -s "$source_path" "$target_path"; then
    echo "$name launch agent already installed"
    return
  fi

  mkdir -p "$(dirname -- "$target_path")"
  launchctl bootout "$domain/$name" 2>/dev/null || true
  cp "$source_path" "$target_path"
  launchctl bootstrap "$domain" "$target_path"
  echo "$name launch agent installed"
}

install_launch_agent local.quit-finder
