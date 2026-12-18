# shellcheck shell=bash
install() {
    require_tools snap
    if ! snap list chromium >/dev/null 2>&1; then
        require_tools sudo
        sudo snap install chromium || fail 'Cannot install the Chromium Snap.'
    fi

    [[ ${DEFAULT_BROWSER:?} == true ]] || return 0
    if [[ -z $DISPLAY && -z $WAYLAND_DISPLAY ]]; then
        echo 'Run Workbench in a desktop session to set Chromium as the default browser.' >&2
        return 0
    fi

    require_tools xdg-settings
    local desktop=chromium_chromium.desktop
    export XDG_DATA_DIRS="${XDG_DATA_DIRS:-/usr/local/share:/usr/share}:/var/lib/snapd/desktop"
    [[ $(xdg-settings get default-web-browser) != "$desktop" ]] || return 0
    xdg-settings set default-web-browser "$desktop" || fail 'Cannot set the default browser.'
    [[ $(xdg-settings get default-web-browser) == "$desktop" ]] \
        || fail 'Chromium is not the default browser.'
}

update() { install; }
