# shellcheck shell=sh
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
export XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"

export WORKBENCH="$XDG_STATE_HOME/workbench/profile"
if [ -x "$WORKBENCH/bin/nvim" ]; then
    export EDITOR=nvim VISUAL=nvim
fi

# Preserve a parent development shell's existing search order.
for dir in /nix/var/nix/profiles/default/bin "$HOME/.local/bin" "$WORKBENCH/bin"; do
    case ":$PATH:" in
        *":$dir:"*) ;;
        *) PATH="$dir:$PATH" ;;
    esac
done

# Ubuntu's ~/.profile puts ~/.local/bin first. Workbench programs take precedence over it.
rest=":$PATH:"
before="${rest%%":$HOME/.local/bin:"*}"
case "$before:" in
    *":$WORKBENCH/bin:"*) ;;
    *)
        PATH="$before:$WORKBENCH/bin${rest#"$before"}"
        PATH="${PATH#:}"
        PATH="${PATH%:}"
        ;;
esac
unset dir before rest
export PATH

case ":${TERMINFO_DIRS:-}:" in
    *":$WORKBENCH/share/terminfo:"*) ;;
    *) export TERMINFO_DIRS="$WORKBENCH/share/terminfo:${TERMINFO_DIRS:-}" ;;
esac

case ":${XDG_DATA_DIRS:-}:" in
    *":$WORKBENCH/share:"*) ;;
    *) export XDG_DATA_DIRS="$WORKBENCH/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" ;;
esac
