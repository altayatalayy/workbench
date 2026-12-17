{ lib, ubuntu }:
let
  key = package: lib.escapeShellArg (if package == null then "" else package);
in
''
  # shellcheck disable=SC1091
  source ${./.}/host.sh || fail 'Cannot load the platform checks.'

  configure_host() {
      install_ubuntu ${key ubuntu.dockerKey} ${key ubuntu.netbirdKey} \
          ${lib.escapeShellArgs ubuntu.packages}
  }
''
