# shellcheck shell=bash
: "${state:?}" "${profile:?}" "${repo:?}"
declare -a sources groups packages snaps conflicts units system_units enabled_units hook_names

install_snaps() {
    (($#)) || return 0
    require_tools snap

    local package
    for package in "$@"; do
        snap list "$package" >/dev/null 2>&1 && continue
        snap list >/dev/null || fail 'Cannot query installed snaps. Check snapd.'
        sudo snap install "$package" || fail "Cannot install the $package snap."
    done
}

join_groups() {
    (($#)) || return 0
    local user memberships group
    user=$(id --user --name) || fail 'Cannot determine the current user.'
    # A login session can lag behind the group database.
    memberships=$(id --groups --name "$user") || fail "Cannot read the groups of $user."
    for group in "$@"; do
        [[ " $memberships " != *" $group "* ]] || continue
        sudo usermod --append --groups "$group" "$user" || fail "Cannot join $group."
    done
}

# Only exchange retained names. Each generation knows how to clean its own resources.
case ${1:-} in
    clean | uninstall)
        "$profile/share/workbench/hooks" clean "${2:-}" || exit 1
        stop_units "${3:-}" "${units[@]}"
        if [[ $1 == uninstall ]]; then
            remove_stale_links
            reload_removed_units
            rm --recursive --force "$state"/{links,links.pending,records,checkout} \
                || fail 'Cannot clear the Workbench state.'
        fi
        exit 0
        ;;
    install | update)
        action=$1
        next=${2:?}
        export tmp=${3:?}
        ;;
    *) fail 'Invalid generation action.' ;;
esac

check_platform "${platform:?}"
require_tools dpkg-query systemctl sudo
if ((${#units[@]})); then
    systemctl --user show-environment >/dev/null || fail 'Sign in to a systemd user session.'
fi
check_conflicts "${conflicts[@]}"
preflight
read_configs "${sources[@]}"
check_configs

install_packages "${packages[@]}"
post_apt
enable_units "${system_units[@]}"
join_groups "${groups[@]}"
install_snaps "${snaps[@]}"

if [[ -e $profile ]]; then
    "$profile/share/workbench/generation" clean "${hook_names[*]}" "${units[*]}" \
        || fail 'Cannot clean the previous generation.'
fi

printf '%s\n' "$repo" >"$state/checkout" || fail 'Cannot record the configuration checkout.'
nix build "$next" --no-link --profile "$profile" || fail 'Cannot activate the Nix profile.'

link_configs
if ((${#units[@]})); then
    start_units "${enabled_units[@]}"
else
    reload_removed_units
fi
"$profile/share/workbench/hooks" "$action" || exit 1

echo 'Workbench is ready. Start a new login session.'
