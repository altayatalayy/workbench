# shellcheck shell=sh
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
export XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"

export WORKBENCH="$HOME/.local/state/workbench/profile"
export EDITOR=nvim VISUAL=nvim

# Preserve a parent development shell's existing search order.
for dir in /nix/var/nix/profiles/default/bin "$HOME/.local/bin" "$WORKBENCH/bin"; do
    case ":$PATH:" in
        *":$dir:"*) ;;
        *) PATH="$dir:$PATH" ;;
    esac
done
unset dir
export PATH

case ":${XDG_DATA_DIRS:-}:" in
    *":$WORKBENCH/share:"*) ;;
    *) export XDG_DATA_DIRS="$WORKBENCH/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" ;;
esac
