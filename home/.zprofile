for _brew in /opt/homebrew/bin/brew /usr/local/bin/brew \
    /home/linuxbrew/.linuxbrew/bin/brew "$HOME/.linuxbrew/bin/brew"; do
    if [[ -x $_brew ]]; then
        eval "$("$_brew" shellenv)"
        break
    fi
done
unset _brew

if [[ $OSTYPE == darwin* ]]; then
    # Added by OrbStack: command-line tools and integration
    # This won't be added again if you remove it.
    source ~/.orbstack/shell/init.zsh 2>/dev/null || :
fi

if command -v luarocks >/dev/null 2>&1; then
    eval "$(luarocks path --bin)"
fi

export ZDOTDIR="$HOME/.config/zsh"

if [ ! -p /tmp/nnn.fifo ]; then
    mkfifo /tmp/nnn.fifo
fi

export NNN_FIFO=/tmp/nnn.fifo
export NNN_PLUG='i:nnn-img-preview;s:-!echo $PWD/$nnn|clip'
export NNN_COPIER="clip"
if [[ $OSTYPE == darwin* ]]; then
    export IMG_PREVIEW_VIEWER=quicklook
fi

# Debian/Ubuntu ship bat as `batcat`.
if command -v bat >/dev/null 2>&1; then
    _bat=bat
elif command -v batcat >/dev/null 2>&1; then
    _bat=batcat
fi
export BAT_THEME_DARK="base16-256"
if [[ -n "$_bat" ]]; then
    export MANPAGER="sh -c 'col -bx | $_bat --theme-dark=base16-256 -l man -p'"
fi
unset _bat

export OPENCODE_EXPERIMENTAL_PLAN_MODE=1

export PLANNOTATOR_PORT=63192
