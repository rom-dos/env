# zsh

export XDG_CONFIG_HOME="$HOME/.config"
# Keep the terminal's own TERM (e.g. Rex's xterm-rex) unless this system has no
# terminfo entry for it, as in a container that Rex's terminfo wasn't installed in.
if ! infocmp "$TERM" >/dev/null 2>&1; then
  export TERM=xterm-256color
fi
export EDITOR='nvim'

bindkey -v

# Login shells have already read .zprofile; only source it for non-login ones.
[[ -o login ]] || source $HOME/.zprofile
source $XDG_CONFIG_HOME/zsh/.zshrc-aliases
source $XDG_CONFIG_HOME/zsh/.zshrc-functions

[[ -r $HOME/.secrets ]] && source $HOME/.secrets

if [[ "$OSTYPE" == "darwin"* ]]; then
  export HOMEBREW_NO_AUTO_UPDATE=1

  export SYSTEM=$_SYSTEM

  export NAVI=$HOME/navi
  export WORKSPACE="$HOME/workspace"
  export NOTO=$NAVI/noto
  export ATN_DIR="$NOTO/-buffer"
  export NVIM_SW_BUFFER_DIR="$_NVIM_SW_BUFFER_DIR"
  export NVIM_OBSD_VAULT_NAME="$_NVIM_OBSD_VAULT_NAME"
  export NVIM_OBSD_VAULT_PATH="$_NVIM_OBSD_VAULT_PATH"
  export NVIM_OBSD_VAULT_NAME_WORK="$_NVIM_OBSD_VAULT_NAME_WORK"
  export NVIM_OBSD_VAULT_PATH_WORK="$_NVIM_OBSD_VAULT_PATH_WORK"

  export PATH="/Applications/Obsidian.app/Contents/MacOS:/opt/homebrew/lib/luarocks/rocks-5.4:$NAVI/navi-scripts:$NAVI/navi-scripts/logging:$HOME/Library/Python/3.9/bin:$PATH"

  if [[ "$SYSTEM" == "navi"* ]]; then
    export OPENAI_API_KEY=$_OPENAI_API_KEY
    export ANTHROPIC_API_KEY=$_ANTHROPIC_API_KEY
    export ELEVENLABS_API_KEY="$_ELEVENLABS_API_KEY"
    export ELEVENLABS_VOICE_ID="$_ELEVENLABS_VOICE_ID"

    source $NAVI/navi-scripts/functions.sh
  fi
fi

if [[ "$SYSTEM" != "navi" && -r $XDG_CONFIG_HOME/zsh/.zshrc-work-functions ]]; then
  source $XDG_CONFIG_HOME/zsh/.zshrc-work-functions
fi

export BUN_INSTALL="$HOME/.bun"

# Cache dir for the completion dump and history; compinit can't write its
# dump without it, which makes it rebuild from scratch on every startup.
[[ -d "$HOME/.cache/zsh" ]] || mkdir -p "$HOME/.cache/zsh"

# Initialize completions once, before bun's script (which runs its own
# compinit when compinit isn't loaded yet).
autoload -Uz compinit
compinit -d "$HOME/.cache/zsh/.zcompdump"

# bun completions
[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"

export PATH="$HOME/.opencode/bin:$HOME/.hunk/bin:$BUN_INSTALL/bin:$HOME/.cargo/bin:$HOME/.local/bin:$PATH"
# drop duplicate PATH entries
typeset -U path

if [[ "$OSTYPE" == "linux"* ]]; then
  [[ -n "$XDG_RUNTIME_DIR" ]] || export XDG_RUNTIME_DIR="/run/user/$(id -u)"

  # make less more friendly for non-text input files, see lesspipe(1)
  [[ -x /usr/bin/lesspipe ]] && eval "$(SHELL=/bin/sh lesspipe)"

  # color support for ls/grep and completion listings
  if [[ -x /usr/bin/dircolors ]]; then
    [[ -r ~/.dircolors ]] && eval "$(dircolors -b ~/.dircolors)" || eval "$(dircolors -b)"
    alias ls='ls --color=auto'
    alias grep='grep --color=auto'
    zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
  fi
fi

export NPM_TOKEN=$_NPM_TOKEN
export GITHUB_USER_NAME="$_GITHUB_USER_NAME"

export N_PRESERVE_NPM=1

export DEFAULT_PORT="8080"
export DEV_PORTS="8080 8081 8082 8083 8084 8085"

# zsh history
HISTSIZE=10000
SAVEHIST=$HISTSIZE
HISTFILE=$HOME/.cache/zsh/history
setopt HIST_IGNORE_DUPS HIST_IGNORE_SPACE APPEND_HISTORY

# Load zsh help files
unalias run-help 2>/dev/null
autoload run-help
for _helpdir in \
  "${HOMEBREW_PREFIX:+$HOMEBREW_PREFIX/share/zsh/help}" \
  "/usr/share/zsh/$ZSH_VERSION/help" \
  /usr/share/zsh/help \
  /usr/local/share/zsh/help; do
  if [[ -n "$_helpdir" && -d "$_helpdir" ]]; then
    HELPDIR="$_helpdir"
    break
  fi
done
unset _helpdir
alias help=run-help

if command -v starship >/dev/null 2>&1; then eval "$(starship init zsh)"; fi

# Notify when a long-running command finishes
if [[ -n "$REX_SESSION" ]] && command -v terminal-notifier >/dev/null 2>&1; then
  autoload -Uz add-zsh-hook
  NOTIFY_THRESHOLD=5
  NOTIFY_IGNORE=(nvim vim vi less man top htop btop ssh claude codex opencode rex lazygit tig fzf f)

  _notify_preexec() {
    _notify_cmd_start=$SECONDS
    _notify_cmd_name=$1
  }

  _notify_precmd() {
    local exit=$?
    [[ -n "$_notify_cmd_start" ]] || return
    local elapsed=$(( SECONDS - _notify_cmd_start ))
    unset _notify_cmd_start
    (( elapsed >= NOTIFY_THRESHOLD )) || return
    (( ${NOTIFY_IGNORE[(Ie)${${(z)_notify_cmd_name}[1]}]} )) && return
    local title
    (( exit == 0 )) && title="✅ Done" || title="❌ Failed ($exit)"
    # Not OSC 777: Rex hides those while the emitting pane is focused.
    # Set terminal-notifier to "Banners" in System Settings so these fade on their own.
    terminal-notifier -title "$title" -message "$_notify_cmd_name (${elapsed}s)" \
      -group "rex-${REX_BLOCK:-$$}" \
      -sound $( (( exit == 0 )) && echo Glass || echo Basso ) >/dev/null 2>&1 &!
  }

  add-zsh-hook preexec _notify_preexec
  add-zsh-hook precmd _notify_precmd
fi

export FZF_DEFAULT_OPTS="$FZF_DEFAULT_OPTS \
  --bind 'alt-g:first,alt-G:last' \
  --bind 'ctrl-d:half-page-down,ctrl-u:half-page-up' \
  --bind 'ctrl-a:select-all,ctrl-x:deselect-all' \
  --bind 'ctrl-/:toggle-preview'"

# Per-machine settings that don't belong in the repo.
[[ -r $ZDOTDIR/.zshrc.local ]] && source $ZDOTDIR/.zshrc.local

# Syntax highlighting must be loaded after other shell integrations.
if [[ -n "$HOMEBREW_PREFIX" && -r "$HOMEBREW_PREFIX/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh" ]]; then
  source "$HOMEBREW_PREFIX/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
elif [[ -r /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]]; then
  source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
fi

if command -v wt >/dev/null 2>&1; then eval "$(command wt config shell init zsh)"; fi
