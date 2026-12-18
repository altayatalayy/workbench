# shellcheck shell=bash
install() {
    [[ $LOCAL_TOKEN == private-value && $MIRROR_TOKEN == mirror-value ]] || return 1
    [[ $CLIENT_TOKEN == client-value && -z $BWS_ACCESS_TOKEN ]]
}

update() { :; }

clean() {
    [[ -z $CLIENT_TOKEN ]]
}
