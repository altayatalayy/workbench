#!/usr/bin/env bash

source lifecycle/common.sh || exit 1
if [[ ! -f /.dockerenv || $HOME != /tmp/workbench-test ]]; then
    fail 'Use bash tests/container.sh to run this test in Docker.'
fi
: "${bundle:?}" "${install:?}" "${update:?}" "${uninstall:?}"

require_tools cat chmod fc-match grep ln mkdir python3 tail

tpm="$HOME/.local/share/tmux/plugins/tpm"
bin="$HOME/bin"
profile="$HOME/profile"
mkdir --parents "$bin" "$profile/bin" "$tpm/bin" "$HOME/.config/git" \
    || fail 'Cannot create fixture directories.'
export PATH="$bin:$PATH"
export TERM=xterm-256color

echo before >"$HOME/.config/git/local.config" || fail 'Cannot create the original Git config.'
ln --symbolic "$bundle/share" "$profile/share" || fail 'Cannot link the bundle resources.'
for tool in alacritty tmux zsh git fzf direnv; do
    ln --symbolic "$bundle/bin/$tool" "$profile/bin/$tool" || fail "Cannot link $tool."
done

cat >"$bin/nix" <<'SH' || fail 'Cannot create the Nix fixture.'
#!/bin/bash
case $1 in
    --extra-experimental-features) [[ $2 == nix-command ]] ;;
    config)
        [[ -f $HOME/.config/nix/nix.conf ]] || exit 1
        echo 'nix-command flakes'
        ;;
    store) [[ $2 == ping ]] ;;
    build)
        [[ $2 == .#default && $3 == --no-link && $4 == --profile ]] || exit 1
        ln --symbolic --force --no-target-directory "$HOME/profile" "$5-1-link" || exit 1
        ln --symbolic --force --no-target-directory profile-1-link "$5"
        ;;
    profile) [[ $2 == wipe-history && $3 == --profile && -d $4 ]] ;;
    flake) [[ $2 == update ]] ;;
    *) exit 1 ;;
esac
SH

cat >"$bin/sudo" <<'SH' || fail 'Cannot create the sudo fixture.'
#!/bin/bash
case $1 in
    tee) cat >>"$HOME/apt-policy" ;;
    install)
        case ${!#} in
            /etc/apt/keyrings/docker.asc) grep --quiet 'BEGIN PGP PUBLIC KEY BLOCK' "$4" ;;
            /etc/apt/sources.list.d/docker.sources) grep --quiet '^Suites: resolute$' "$3" ;;
            *) exit 1 ;;
        esac
        ;;
    systemctl) echo "$*" >>"$HOME/services" ;;
    apt-get | env) echo "$*" >>"$HOME/apt-log" ;;
    *) exit 1 ;;
esac
SH

cat >"$bin/vendor" <<'SH' || fail 'Cannot create the CLI fixture.'
#!/bin/bash
name=${0##*/}
[[ $1 == update && $name != "$FAIL_CLI" ]] || exit 1
echo "$name" >>"$HOME/cli-log"
SH

cat >"$bin/curl" <<'SH' || fail 'Cannot create the vendor installer fixture.'
#!/bin/bash
[[ $5 == --output && -n $6 ]] || exit 1
printf 'install "$HOME/bin/vendor" "$HOME/.local/bin/%s"\n' "${6##*/}" >"$6"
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

for stub in "$tpm/tpm" "$bin/copilot"; do
    ln --symbolic /bin/true "$stub" || fail "Cannot create $stub."
done
chmod +x "$bin"/{nix,sudo,curl,nvim,apt-config} "$tpm/bin/install_plugins" \
    || fail 'Cannot mark fixtures executable.'

if XDG_CONFIG_HOME="$HOME/ignored" bash bootstrap.sh 2>"$HOME/error"; then
    fail 'Bootstrap succeeded even though Nix ignored the new settings.'
fi
grep --quiet 'Check that Nix reads' "$HOME/error" || fail 'Missing Nix configuration error.'

bash bootstrap.sh || fail 'Cannot enable flakes for an existing Nix installation.'
bash bootstrap.sh || fail 'Cannot repeat bootstrap.'
config="$HOME/.config/nix/nix.conf"
[[ $(<"$config") == $'\nextra-experimental-features = nix-command flakes' ]] \
    || fail 'Bootstrap wrote unexpected or duplicate Nix settings.'

if "$update" 2>"$HOME/error"; then
    fail 'Update succeeded without an installation.'
fi
grep --quiet 'before updating' "$HOME/error" || fail 'Missing update prerequisite message.'

cat >"$bin/dpkg-query" <<'SH' || fail 'Cannot create the conflicting packages fixture.'
#!/bin/bash
case ${!#} in
    docker.io | runc) echo installed ;;
    *) exit 1 ;;
esac
SH
chmod +x "$bin/dpkg-query" || fail 'Cannot enable the conflicting packages fixture.'
if "$install" 2>"$HOME/error"; then
    fail 'Installed over conflicting Docker packages.'
fi
grep --quiet 'docker.io runc' "$HOME/error" || fail 'Missing Docker conflicts.'
[[ ! -e $HOME/apt-log ]] || fail 'Modified packages before reporting conflicts.'
rm "$bin/dpkg-query" || fail 'Cannot clear the Docker conflicts.'

if FAIL_EDITOR=1 "$install" 2>"$HOME/error"; then
    fail 'An editor error did not stop the installation.'
fi
grep --quiet 'Neovim setup failed' "$HOME/error" || fail 'Missing editor error.'
state="$HOME/.local/state/workbench"
[[ -L $state/profile ]] || fail 'Missing generation after editor failure.'

"$install" || fail 'Cannot retry a failed installation.'
"$install" || fail 'Cannot repeat an installation.'

grep --quiet '^systemctl enable --now containerd.service docker.service$' "$HOME/services" \
    || fail 'Docker services were not enabled.'
apt_log=$(<"$HOME/apt-log")
for package in docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin; do
    grep --quiet --fixed-strings " $package " <<<"${apt_log} " || fail "Missing $package."
done

policy=$(<"$HOME/apt-policy")
"$update" || fail 'Cannot update an installation.'
[[ $(<"$HOME/apt-log") == "$apt_log" ]] || fail 'Update changed Ubuntu packages.'
[[ $(<"$HOME/apt-policy") == "$policy" ]] || fail 'Update rewrote the APT policy.'
[[ $(<"$HOME/cli-log") == $'codex\nclaude' ]] || fail 'Unexpected vendor updates.'
grep --quiet 'Unattended-Upgrade "1"' "$HOME/apt-policy" || fail 'Daily upgrades are disabled.'
[[ $(tail --lines=1 "$HOME/editor-log") == update ]] || fail 'The editor did not update.'
[[ -x $HOME/.local/bin/claude && -L $HOME/.config/nvim ]] || fail 'Missing CLI or editor.'
[[ ! -e $HOME/.local/bin/copilot ]] || fail 'Reinstalled a user-owned CLI.'

# Simulate a new login without changing the environment for the remaining lifecycle tests.
(
    generator=/usr/lib/systemd/user-environment-generators/30-systemd-environment-d-generator
    settings=$(XDG_DATA_DIRS=/usr/share/gnome:/usr/share "$generator") \
        || fail 'Cannot generate the desktop environment.'
    while IFS= read -r setting; do
        case $setting in
            PATH=*) export PATH="${setting#*=}" ;;
            XDG_DATA_DIRS=*) export XDG_DATA_DIRS="${setting#*=}" ;;
        esac
    done <<<"$settings"

    [[ $(command -v alacritty) == "$state/profile/bin/alacritty" ]] || fail 'Missing Alacritty.'
    [[ :$XDG_DATA_DIRS: == *:/usr/share/gnome:* ]] || fail 'Lost existing XDG data directories.'

    python3 - <<'PYTHON' || fail 'Cannot discover Alacritty and its icon.'
from pathlib import Path
from gi.repository import Gio, GLib

app = next(a for a in Gio.AppInfo.get_all() if a.get_id() == "Alacritty.desktop")
assert app.should_show()
icon = app.get_icon().to_string()
assert any((Path(root) / "icons/hicolor/scalable/apps" / f"{icon}.svg").is_file()
           for root in GLib.get_system_data_dirs())
PYTHON

    font=$(fc-match --format='%{file}' 'Hack Nerd Font') || fail 'Font lookup failed.'
    [[ $font == "$state/profile/share/fonts/"* ]] || fail "Unexpected font match: $font."
) || exit 1

if FAIL_CLI=codex "$update" 2>"$HOME/error"; then
    fail 'Ignored a failed CLI update.'
fi
grep --quiet 'Cannot update codex' "$HOME/error" || fail 'Missing CLI update error.'

environment="$HOME/.config/environment.d/99-workbench.conf"
"$uninstall" || fail 'Cannot uninstall Workbench.'
[[ ! -L $environment ]] || fail 'Left the desktop environment configuration linked.'
[[ ! -L $state/profile && ! -L $state/profile-1-link ]] || fail 'Left profile links behind.'

# Interrupt removal between deleting the current generation and the profile symlink.
ln --symbolic profile-1-link "$state/profile" || fail 'Cannot simulate interrupted removal.'
"$uninstall" || fail 'Cannot resume uninstall.'
[[ ! -L $state/profile ]] || fail 'Left a dangling profile.'

"$uninstall" || fail 'Cannot repeat uninstall.'
[[ $(<"$HOME/.config/git/local.config") == before ]] || fail 'Lost the original Git config.'
[[ ! -L $HOME/.config/nvim ]] || fail 'Left Neovim linked.'
[[ -x $HOME/.local/bin/claude && -x $HOME/.local/bin/codex ]] || fail 'Removed an AI tool.'

echo 'Ubuntu lifecycle and failure recovery passed.'
