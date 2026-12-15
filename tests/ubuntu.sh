#!/usr/bin/env bash
source lifecycle/common.sh || exit 1
if [[ ! -f /.dockerenv || $HOME != /tmp/workbench-test ]]; then
    fail 'Use bash tests/container.sh to run this test in Docker.'
fi
: "${bundle:?}" "${install:?}" "${update:?}" "${uninstall:?}"

tpm="$HOME/.local/share/tmux/plugins/tpm"
bin="$HOME/bin"
profile="$HOME/profile"
mkdir --parents "$bin" "$profile/bin" "$tpm/bin" "$HOME/.config/git" \
    || fail 'Cannot create fixture directories.'
export PATH="$bin:$PATH"
export TERM=xterm-256color

echo before >"$HOME/.config/git/config" || fail 'Cannot create the original Git config.'
ln --symbolic "$bundle/share" "$profile/share" || fail 'Cannot link the bundle resources.'
for tool in tmux zsh git fzf direnv; do
    ln --symbolic "$bundle/bin/$tool" "$profile/bin/$tool" || fail "Cannot link $tool."
done

cat >"$bin/nix" <<'SH' || fail 'Cannot create the Nix fixture.'
#!/bin/bash
case $1 in
    build) ln --symbolic --force --no-target-directory "$HOME/profile" "$4" ;;
    flake) [[ $2 == update ]] ;;
    *) exit 1 ;;
esac
SH

cat >"$bin/sudo" <<'SH' || fail 'Cannot create the sudo fixture.'
#!/bin/bash
case $1 in
    tee) cat >"$HOME/apt-policy" ;;
    systemctl) [[ $2 == enable ]] ;;
    apt-get | env) exit 0 ;;
    *) exit 1 ;;
esac
SH

cat >"$bin/curl" <<'SH' || fail 'Cannot create the vendor installer fixture.'
#!/bin/bash
[[ $5 == --output && -n $6 ]] || exit 1
name=${6##*/}
printf 'touch "$HOME/.local/bin/%s" && chmod +x "$HOME/.local/bin/%s"\n' "$name" "$name" >"$6"
SH

cat >"$bin/nvim" <<'SH' || fail 'Cannot create the Neovim fixture.'
#!/bin/bash
[[ -z $FAIL_EDITOR ]] || exit 1
echo "$WORKBENCH_SYNC" >>"$HOME/editor-log"
SH

cat >"$bin/apt-config" <<'SH' || fail 'Cannot create the APT fixture.'
#!/bin/bash
echo 'Unattended-Upgrade::Allowed-Origins ubuntu-security'
SH

cat >"$tpm/bin/install_plugins" <<'SH' || fail 'Cannot create the TPM fixture.'
#!/bin/bash
[[ $(tmux show-options -gv default-shell) == "$HOME/.local/state/workbench/profile/bin/zsh" ]]
SH
ln --symbolic install_plugins "$tpm/bin/update_plugins" || fail 'Cannot link the TPM update step.'
for stub in "$bin/fc-cache" "$bin/systemctl" "$tpm/tpm" "$bin/copilot"; do
    ln --symbolic /bin/true "$stub" || fail "Cannot create $stub."
done
chmod +x "$bin"/{nix,sudo,curl,nvim,apt-config} "$tpm/bin/install_plugins" \
    || fail 'Cannot mark fixtures executable.'

if "$update" 2>"$HOME/error"; then
    fail 'Update succeeded without an installation.'
fi
grep --quiet 'before updating' "$HOME/error" || fail 'Missing update prerequisite message.'
if FAIL_EDITOR=1 "$install" 2>"$HOME/error"; then
    fail 'An editor error did not stop the installation.'
fi
grep --quiet 'Neovim setup failed' "$HOME/error" || fail 'Missing editor error.'
[[ ! -e $HOME/.local/state/workbench/installed ]] || fail 'Recorded a failed installation.'

"$install" || fail 'Cannot retry a failed installation.'
"$install" || fail 'Cannot repeat an installation.'
"$update" || fail 'Cannot update an installation.'
grep --quiet 'Unattended-Upgrade "1"' "$HOME/apt-policy" || fail 'Daily upgrades are disabled.'
[[ $(tail --lines=1 "$HOME/editor-log") == update ]] || fail 'The editor did not update.'
[[ -x $HOME/.local/bin/claude && -L $HOME/.config/nvim ]] || fail 'Missing CLI or editor.'
[[ ! -e $HOME/.local/bin/copilot ]] || fail 'Reinstalled a user-owned CLI.'

echo changed >"$HOME/.local/bin/codex" || fail 'Cannot simulate an independent CLI update.'
"$uninstall" || fail 'Cannot uninstall Workbench.'
"$uninstall" || fail 'Cannot repeat uninstall.'
[[ $(<"$HOME/.config/git/config") == before ]] || fail 'Lost the original Git config.'
[[ ! -L $HOME/.config/nvim && ! -e $HOME/.local/bin/claude ]] || fail 'Incomplete removal.'
[[ $(<"$HOME/.local/bin/codex") == changed ]] || fail 'Removed an independently updated CLI.'
echo 'Ubuntu lifecycle and failure recovery passed.'
