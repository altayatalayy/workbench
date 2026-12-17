# shellcheck shell=bash
install() {
    [[ $CLIENT_TOKEN == client-value && -z $BWS_ACCESS_TOKEN ]]
}

update() { :; }

clean() {
    [[ -z $CLIENT_TOKEN ]]
}
