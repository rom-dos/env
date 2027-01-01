# Packages installed by install.sh (sourced, not executed).
#
# Entries are "<package>" or "<package>:<check>". A package is skipped when
# <check> is already available, whatever installed it (Homebrew, apt, a
# vendor installer...). <check> defaults to the last path segment of the
# package name and is either a command on PATH or, if it starts with "/" or
# "~", a path that must exist. An empty <check> ("<package>:") means only
# skip it if Homebrew already has it installed.

# Homebrew formulae for macOS and Linux.
brew_formulae=(
  git
  starship
  zsh-syntax-highlighting:
  fzf
  bat
  jq
  gh
  lazygit
  zoxide
  yazi
  poppler:pdftoppm
  bookokrat
  nnn
  neovim:
  ripgrep:rg
  fd
  node
  tree-sitter-cli:tree-sitter
  luarocks
  oven-sh/bun/bun
  worktrunk:wt
  hunk
  opencode
  beads:bd
  timewarrior:timew
  task
)

brew_formulae_macos=(
  terminal-notifier
  mpd
  ncmpcpp
  yt-dlp
  ffmpeg
  plannotator/tap/plannotator-tui
  homebrew-zathura/zathura/zathura
  homebrew-zathura/zathura/zathura-pdf-poppler:
)

brew_formulae_linux=(
  lsof
  bc
)

brew_casks_macos=(
  ghostty:/Applications/Ghostty.app
  rex-app:/Applications/Rex.app
  nikitabobko/tap/aerospace:/Applications/AeroSpace.app
  obsidian:/Applications/Obsidian.app
  orbstack:/Applications/OrbStack.app
)

# apt packages needed on Linux before Homebrew can be installed, plus zsh
# (from apt rather than Homebrew so it's listed in /etc/shells for chsh).
apt_packages=(
  build-essential:make
  procps:ps
  curl
  file
  git
  zsh
)

# Tools installed with their vendor's script: "<check>|<install command>".
vendor_installs=(
  "claude|curl -fsSL https://claude.ai/install.sh | bash"
  "plannotator|curl -fsSL https://plannotator.ai/install.sh | bash"
)

# Oldest Neovim install.sh accepts. If the nvim on PATH is older, it installs
# the latest release from GitHub into ~/.local/bin, ahead of brew and apt.
nvim_min_version=0.12.6

gh_extensions=(
  dlvhdr/gh-dash
)
