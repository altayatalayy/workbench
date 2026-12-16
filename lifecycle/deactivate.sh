# shellcheck shell=bash
: "${state:?}" "${profile:?}" "${generation:?}"

# An interrupted uninstall can leave the profile link without its generation.
if [[ -e $profile ]]; then
    run_hooks clean
fi

remove_stale_links
stow_configs --delete

if [[ -L $state/$generation ]]; then
    nix profile wipe-history --profile "$profile" || fail 'Cannot remove old profile generations.'
    unlink "$state/$generation" || fail 'Cannot remove the current generation.'
fi

rm --recursive --force "$state/links" "$state/links.pending" "$state/records" \
    || fail 'Cannot clear the Workbench state.'
unlink "$profile" || fail 'Cannot unlink the Workbench profile.'

echo 'Workbench removed. Nix, host settings, host packages and application data remain.'
