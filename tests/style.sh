#!/usr/bin/env bash
source lifecycle/common.sh || exit 1
require_tools deadnix nixfmt shfmt shellcheck stylua zsh awk

shopt -s dotglob globstar
files=()
nix=()
bash=()
lua=()
for file in * lifecycle/** packages/** platforms/** tests/**; do
    [[ -f $file ]] || continue
    case $file in
        flake.lock | */nvim-pack-lock.json) continue ;;
        packages/zsh/dotfiles/*)
            zsh -fn "$file" || fail "Invalid Zsh syntax in $file."
            ;;
        *.nix) nix+=("$file") ;;
        *.sh) bash+=("$file") ;;
        *.lua) lua+=("$file") ;;
    esac
    files+=("$file")
done

deadnix --fail "${nix[@]}" || fail 'Remove unused Nix bindings.'
nixfmt --check "${nix[@]}" || fail 'Format the Nix sources with nixfmt.'
shfmt --diff "${bash[@]}" || fail 'Format the shell sources with shfmt.'
stylua --check "${lua[@]}" || fail 'Format Lua files with stylua.'
# writeShellApplication checks each assembled lifecycle command with ShellCheck.
shellcheck --external-sources bootstrap.sh packages/shell/dotfiles/.config/shell/env.sh tests/*.sh \
    || fail 'ShellCheck failed.'
awk '
    length > 100 {
        print FILENAME ":" FNR ": line exceeds 100 characters"
        failed = 1
    }
    END { exit failed }
' "${files[@]}" || fail 'Wrap long lines.'
