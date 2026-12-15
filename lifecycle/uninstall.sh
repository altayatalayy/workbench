# shellcheck shell=bash
require_tools fc-cache
unlink_configs
uninstall_ai

for link in "$fonts" "$launcher"; do
    if [[ -L $link && $(readlink "$link") == "$profile/"* ]]; then
        unlink "$link" || fail "Cannot remove $link."
    fi
done
if [[ -L $profile ]]; then
    unlink "$profile" || fail "Cannot unlink the Workbench profile at $profile."
fi
fc-cache || fail 'Cannot refresh the font cache.'
rm --force "$state/installed" "$state/repo" || fail "Cannot clear the records in $state."
echo 'Workbench removed. Host packages, system settings, Nix and application data remain installed.'
