#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"

usage() {
  cat <<'EOF'
Usage: install.sh [--links-only]

Links the configs in home/ into $HOME, then installs any packages from
packages.sh that aren't already available and makes zsh the login shell.

  --links-only   only create the links; skip packages and the login shell
EOF
}

install_packages=true
for arg in "$@"; do
  case "$arg" in
    --links-only) install_packages=false ;;
    -h|--help) usage; exit 0 ;;
    *) echo "error: unknown option: $arg" >&2; usage >&2; exit 2 ;;
  esac
done

is_macos() {
  [[ "$OSTYPE" == darwin* ]]
}

is_linux() {
  [[ "$OSTYPE" == linux* ]]
}

warnings=()
warn() {
  echo "warning: $*" >&2
  warnings+=("$*")
}

link_config() {
  local relative_path="$1"
  local target_path="${2:-$relative_path}"
  local name="${relative_path##*/}"
  local source_dir="$script_dir/home/$relative_path"
  local target_dir="$HOME/$target_path"
  local backup_dir="$target_dir.bk"
  local backup_created=false

  if [[ ! -e "$source_dir" ]]; then
    warn "$name config not found at $source_dir"
    return 0
  fi

  mkdir -p "$(dirname -- "$target_dir")"

  if [[ -L "$target_dir" && "$target_dir" -ef "$source_dir" ]]; then
    return 0
  fi

  if [[ -e "$target_dir" || -L "$target_dir" ]]; then
    if [[ -e "$backup_dir" || -L "$backup_dir" ]]; then
      warn "not linking $target_dir: it exists and so does its backup $backup_dir"
      return 0
    fi

    mv "$target_dir" "$backup_dir"
    backup_created=true
  fi

  ln -s "$source_dir" "$target_dir"
  echo "Linked $target_dir"

  if [[ "$backup_created" == true ]]; then
    echo "Backup created at $backup_dir"
  fi
}

repo_git() {
  git -C "$script_dir" "$@"
}

# Moves the files git ignores in home/<dir> to the same place under $HOME/<dir>.
move_ignored_files() {
  local relative_dir="$1"
  local path target
  while IFS= read -r -d '' path; do
    path="${path%/}"
    target="$HOME/${path#home/}"
    if [[ -e "$target" || -L "$target" ]]; then
      warn "not moving $script_dir/$path: $target already exists"
      continue
    fi
    mkdir -p "$(dirname -- "$target")"
    mv "$script_dir/$path" "$target"
    echo "Moved $path out of the repo to $target"
  done < <(repo_git ls-files -z --others --ignored --exclude-standard --directory -- "home/$relative_dir")
}

# Links each file in home/<dir> (tracked, or new and not ignored) on its own,
# so whatever tools write into $HOME/<dir> stays out of the repo.
link_files() {
  local relative_dir="$1"
  local source_dir="$script_dir/home/$relative_dir"
  local target_dir="$HOME/$relative_dir"
  local path link

  # Earlier versions linked the whole directory: turn that link into a real
  # directory and move the runtime files that collected in the repo into it.
  if [[ -L "$target_dir" && "$target_dir" -ef "$source_dir" ]]; then
    rm "$target_dir"
    mkdir -p "$target_dir"
    echo "Converted $target_dir from a directory link to per-file links"
    move_ignored_files "$relative_dir"
  fi

  while IFS= read -r -d '' path; do
    [[ "${path##*/}" == test_* ]] && continue
    link_config "${path#home/}"
  done < <(repo_git ls-files -z --cached --others --exclude-standard -- "home/$relative_dir")

  # Remove links to files that have since been deleted from the repo.
  while IFS= read -r -d '' link; do
    if [[ "$(readlink "$link")" == "$source_dir/"* && ! -e "$link" ]]; then
      rm "$link"
      echo "Removed stale link $link"
    fi
  done < <(find "$target_dir" -type l -print0 2>/dev/null)
}

link_config .config/nvim
link_files .config/opencode
link_config .config/starship.toml
link_files .config/zsh
link_config .config/worktrunk
link_config .config/yazi
link_config .config/gh-dash
link_files .local/bin
link_config .zshenv
link_config .zprofile
link_config .hushlogin
link_config .gitconfig
link_config .gitignore_global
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

with_sudo() {
  if [[ $EUID -eq 0 ]]; then
    "$@"
  else
    sudo "$@"
  fi
}

# "<package>:<check>" -> "<package>"
entry_package() {
  echo "${1%%:*}"
}

# "<package>:<check>" -> "<check>"; defaults to the package's last path segment.
entry_check() {
  if [[ "$1" == *:* ]]; then
    echo "${1#*:}"
  else
    echo "${1##*/}"
  fi
}

# A check is either a command on PATH or a path ("/..." or "~/...") that exists.
is_present() {
  local check="$1"
  if [[ -z "$check" ]]; then
    return 1
  elif [[ "$check" == /* || "$check" == "~"* ]]; then
    [[ -e "${check/#\~/$HOME}" ]]
  else
    command -v "$check" >/dev/null 2>&1
  fi
}

# Prints the package of each entry whose check isn't present.
missing_packages() {
  local entry
  for entry in "$@"; do
    is_present "$(entry_check "$entry")" || entry_package "$entry"
  done
}

load_brew_env() {
  local brew
  for brew in /opt/homebrew/bin/brew /usr/local/bin/brew \
    /home/linuxbrew/.linuxbrew/bin/brew "$HOME/.linuxbrew/bin/brew"; do
    if [[ -x "$brew" ]]; then
      eval "$("$brew" shellenv)"
      return 0
    fi
  done
  return 1
}

install_apt_prerequisites() {
  is_linux || return 0
  if ! command -v apt-get >/dev/null 2>&1; then
    warn "apt-get not found; install these yourself if missing: ${apt_packages[*]%%:*}"
    return 0
  fi

  local missing
  missing=($(missing_packages "${apt_packages[@]}"))
  ((${#missing[@]})) || return 0

  echo "Installing with apt: ${missing[*]}"
  with_sudo apt-get update \
    && with_sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y "${missing[@]}" \
    || warn "apt-get install failed for: ${missing[*]}"
}

ensure_brew() {
  load_brew_env && return 0

  echo "Installing Homebrew"
  NONINTERACTIVE=1 /bin/bash -c \
    "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" \
    || { warn "Homebrew install failed"; return 1; }
  load_brew_env || { warn "Homebrew installed but brew wasn't found"; return 1; }
}

# Usage: brew_install_missing formula|cask <entries...>
brew_install_missing() {
  local kind="$1"
  shift
  local missing=() entry package
  for entry in "$@"; do
    package="$(entry_package "$entry")"
    is_present "$(entry_check "$entry")" && continue
    brew list "--$kind" "${package##*/}" >/dev/null 2>&1 && continue
    missing+=("$package")
  done
  ((${#missing[@]})) || return 0

  if [[ -z "${brew_updated:-}" ]]; then
    brew update || warn "brew update failed"
    brew_updated=1
  fi

  for package in "${missing[@]}"; do
    # Homebrew 6+ only installs from third-party taps that have been trusted.
    if [[ "$package" == */*/* ]] && brew trust --help >/dev/null 2>&1; then
      brew trust "--$kind" "$package" || warn "couldn't trust $package"
    fi
    echo "Installing $package"
    brew install "--$kind" "$package" || warn "brew install failed: $package"
  done
}

# Homebrew's zathura only finds plugins linked into its own lib/zathura.
link_zathura_plugins() {
  local zathura_prefix plugin_prefix plugin_dir name
  zathura_prefix="$(brew --prefix zathura 2>/dev/null)" || return 0
  [[ -d "$zathura_prefix" ]] || return 0
  plugin_dir="$zathura_prefix/lib/zathura"
  mkdir -p "$plugin_dir"
  for name in cb djvu pdf-mupdf pdf-poppler ps; do
    plugin_prefix="$(brew --prefix "zathura-$name" 2>/dev/null)" || continue
    if [[ -f "$plugin_prefix/lib$name.dylib" ]]; then
      ln -sf "$plugin_prefix/lib$name.dylib" "$plugin_dir/"
    fi
  done
}

# Succeeds if dotted version $1 is at least $2.
version_at_least() {
  local IFS=. i
  local -a have=($1) want=($2)
  for i in 0 1 2; do
    ((${have[i]:-0} > ${want[i]:-0})) && return 0
    ((${have[i]:-0} < ${want[i]:-0})) && return 1
  done
  return 0
}

# Prints the version of the nvim at path $1, or nothing if it doesn't run.
nvim_version() {
  { "$1" --version 2>/dev/null || true; } | sed -n '1s/^NVIM v\([0-9.]*\).*/\1/p'
}

install_nvim_release() {
  local os arch name tmp opt_dir="$HOME/.local/opt"
  if is_macos; then os=macos; else os=linux; fi
  case "$(uname -m)" in
    x86_64|amd64) arch=x86_64 ;;
    arm64|aarch64) arch=arm64 ;;
    *) warn "no Neovim release for $(uname -m)"; return 1 ;;
  esac
  name="nvim-$os-$arch"

  echo "Installing the latest Neovim release from GitHub"
  tmp="$(mktemp -d)"
  if curl -fsSL "https://github.com/neovim/neovim/releases/latest/download/$name.tar.gz" \
    | tar -xz -C "$tmp"; then
    mkdir -p "$opt_dir" "$HOME/.local/bin"
    rm -rf "$opt_dir/nvim"
    mv "$tmp/$name" "$opt_dir/nvim"
    ln -sfn "$opt_dir/nvim/bin/nvim" "$HOME/.local/bin/nvim"
  else
    warn "Neovim download failed"
  fi
  rm -rf "$tmp"
}

# Shells put ~/.local/bin first on PATH, so a release installed there wins.
ensure_nvim() {
  local nvim version
  nvim="$HOME/.local/bin/nvim"
  [[ -x "$nvim" ]] || nvim="$(command -v nvim || true)"
  version="$(nvim_version "$nvim")"
  if [[ -n "$version" ]] && version_at_least "$version" "$nvim_min_version"; then
    return 0
  fi

  echo "nvim ${version:-not found} is older than $nvim_min_version"
  install_nvim_release || return 0
  version="$(nvim_version "$HOME/.local/bin/nvim")"
  if [[ -n "$version" ]] && version_at_least "$version" "$nvim_min_version"; then
    echo "Installed nvim $version to $HOME/.local/bin/nvim"
  else
    warn "nvim ${version:-not found} is still older than $nvim_min_version"
  fi
}

install_vendor_tools() {
  local entry check command
  for entry in "${vendor_installs[@]}"; do
    check="${entry%%|*}"
    command="${entry#*|}"
    is_present "$check" && continue
    echo "Installing $check"
    bash -c "$command" || warn "install failed: $check ($command)"
  done
}

install_gh_extensions() {
  local extension
  if ! command -v gh >/dev/null 2>&1; then
    warn "gh not found; skipped gh extensions: ${gh_extensions[*]}"
    return 0
  fi
  for extension in "${gh_extensions[@]}"; do
    gh extension list 2>/dev/null | grep -q "${extension##*/}" && continue
    echo "Installing gh extension $extension"
    gh extension install "$extension" \
      || warn "gh extension install failed: $extension (run 'gh auth login' first?)"
  done
}

current_login_shell() {
  if is_macos; then
    dscl . -read "/Users/$(id -un)" UserShell 2>/dev/null | awk '{print $2}'
  elif command -v getent >/dev/null 2>&1; then
    getent passwd "$(id -un)" | cut -d: -f7
  else
    echo "${SHELL:-}"
  fi
}

set_login_shell() {
  local zsh_path
  if is_macos; then
    zsh_path=/bin/zsh
  else
    zsh_path="$(command -v zsh || true)"
  fi
  if [[ -z "$zsh_path" ]]; then
    warn "zsh not found; login shell not changed"
    return 0
  fi
  [[ "$(current_login_shell)" == */zsh ]] && return 0

  if ! grep -qx "$zsh_path" /etc/shells 2>/dev/null; then
    echo "$zsh_path" | with_sudo tee -a /etc/shells >/dev/null \
      || { warn "couldn't add $zsh_path to /etc/shells"; return 0; }
  fi

  echo "Setting login shell to $zsh_path"
  # Passwordless sudo first (containers usually have no user password), then
  # plain chsh, which prompts for the user's password.
  sudo -n chsh -s "$zsh_path" "$(id -un)" 2>/dev/null \
    || { [[ -t 0 ]] && chsh -s "$zsh_path"; } \
    || warn "couldn't change login shell; run: chsh -s $zsh_path"
}

report_missing() {
  local checks=() entry
  for entry in "${brew_formulae[@]}" "${apt_packages[@]}"; do
    checks+=("$(entry_check "$entry")")
  done
  if is_macos; then
    for entry in "${brew_formulae_macos[@]}" "${brew_casks_macos[@]}"; do
      checks+=("$(entry_check "$entry")")
    done
  else
    for entry in "${brew_formulae_linux[@]}"; do
      checks+=("$(entry_check "$entry")")
    done
  fi
  for entry in "${vendor_installs[@]}"; do
    checks+=("${entry%%|*}")
  done

  local check
  for check in "${checks[@]}"; do
    [[ -z "$check" ]] && continue
    is_present "$check" || warn "still missing after install: $check"
  done
}

if [[ "$install_packages" == true ]]; then
  # Detect tools from vendor installers that aren't on PATH in a fresh shell.
  export PATH="$HOME/.local/bin:$HOME/.bun/bin:$HOME/.opencode/bin:$HOME/.cargo/bin:$PATH"
  export HOMEBREW_NO_AUTO_UPDATE=1

  source "$script_dir/packages.sh"

  install_apt_prerequisites
  if ensure_brew; then
    brew_install_missing formula "${brew_formulae[@]}"
    if is_macos; then
      brew_install_missing formula "${brew_formulae_macos[@]}"
      brew_install_missing cask "${brew_casks_macos[@]}"
      link_zathura_plugins
    else
      brew_install_missing formula "${brew_formulae_linux[@]}"
    fi
  fi
  ensure_nvim
  install_vendor_tools
  install_gh_extensions
  set_login_shell
  report_missing
fi

if ((${#warnings[@]})); then
  echo
  echo "Finished with ${#warnings[@]} warning(s):"
  printf '  - %s\n' "${warnings[@]}"
fi
