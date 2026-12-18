# shellcheck shell=bash
install() {
    load_secrets
    [[ $LOCAL_TOKEN == private-value && $MIRROR_TOKEN == mirror-value ]] || return 1
    [[ $CLIENT_TOKEN == client-value && $CLIENT_MODE == test ]] || return 1
    [[ $BWS_ACCESS_TOKEN != company-token && -z $BWS_SERVER_URL ]]
}

update() { load_secrets; }

clean() {
    [[ -z $CLIENT_TOKEN && $CLIENT_MODE == test ]]
}
