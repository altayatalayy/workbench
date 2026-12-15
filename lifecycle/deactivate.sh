# shellcheck shell=bash
: "${state:?}" "${profile:?}" "${generation:?}"

remove_stale_links
stow_configs --delete

if [[ -L $state/$generation ]]; then
    nix profile wipe-history --profile "$profile" || fail 'Cannot remove old profile generations.'
    unlink "$state/$generation" || fail 'Cannot remove the current generation.'
fi

rm --force "$state/links" "$state/links.pending" || fail 'Cannot clear the dotfile lists.'
unlink "$profile" || fail 'Cannot unlink the Workbench profile.'

echo 'Workbench removed. Host settings, packages, Nix, AI tools and application data remain.'
