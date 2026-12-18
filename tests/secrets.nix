{ framework, pkgs }:
let
  inherit (framework) profiles evaluate;
  id = "12345678-1234-1234-1234-123456789abc";
  setupId = "22222222-2222-2222-2222-222222222222";

  fromBws = profile: id: {
    bws = {
      inherit profile id;
    };
  };

  # A stand-in program shows the selected profile and exits with PROBE_STATUS.
  probe =
    { secretOptions, ... }:
    {
      options.programs.probe.profiles = secretOptions.profiles "probe";
      config.wrappers.probe = {
        package = pkgs.writeShellApplication {
          name = "probe";
          text = ''
            printf 'token=%s mode=%s args=%s stdin=%s\n' "''${PROBE_TOKEN:-}" "''${PROBE_MODE:-}" \
                "$*" "$(cat)"
            exit "''${PROBE_STATUS:-0}"
          '';
        };
        passthrough = {
          variables = [ "PROBE_TOKEN" ];
          arguments = [
            [ "--help" ]
            [ "auth" ]
          ];
          except = [
            [
              "auth"
              "credential"
            ]
          ];
        };
      };
    };

  accounts = {
    programs.bws.profiles = {
      work = {
        secrets.BWS_ACCESS_TOKEN.keyring.name = "bws-work";
        environment.BWS_SERVER_URL = "https://vault.example";
      };
      mirror.secrets.BWS_ACCESS_TOKEN.keyring.name = "bws-mirror";
    };
  };
in
{
  inherit id setupId fromBws;

  custom = evaluate {
    modules = [
      profiles.integrations
      probe
      accounts
      (
        { config, ... }:
        let
          inherit (config.programs.bws.profiles) work mirror;
        in
        {
          programs.github.profiles = {
            default.secrets.GH_TOKEN.keyring.name = "github-personal";
            work = {
              activation.directories = [ "client projects" ];
              secrets.GH_TOKEN = fromBws work.ref id;
            };
            home = {
              activation.directories = [ "client projects/home" ];
              secrets.GH_TOKEN.keyring.name = "github-personal";
            };
          };

          programs.probe.profiles = {
            default = {
              secrets.PROBE_TOKEN.keyring.name = "github-personal";
              environment.PROBE_MODE = "default";
            };
            work = {
              activation.directories = [ "client projects" ];
              secrets.PROBE_TOKEN = fromBws work.ref id;
              environment.PROBE_MODE = "work";
            };
            deep = {
              activation.directories = [ "client projects/home/deep" ];
              environment.PROBE_MODE = "deep";
            };
          };

          programs.netbird.profiles.default.secrets.NETBIRD_SETUP_KEY = fromBws work.ref setupId;
          hooks.client = {
            script = ./fixtures/client.sh;
            after = [ "netbird" ];
            profiles.default = {
              secrets = {
                CLIENT_TOKEN = fromBws work.ref id;
                MIRROR_TOKEN = fromBws mirror.ref id;
                LOCAL_TOKEN.keyring.name = "github-personal";
              };
              environment.CLIENT_MODE = "test";
            };
          };
        }
      )
    ];
  };

  # A default profile alone needs no directory rules.
  fallback = evaluate {
    modules = [
      profiles.integrations
      accounts
      (
        { config, ... }:
        {
          programs.github.profiles.default.secrets.GH_TOKEN =
            fromBws config.programs.bws.profiles.work.ref id;
        }
      )
    ];
  };
}
