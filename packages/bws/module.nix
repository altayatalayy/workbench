{
  config,
  lib,
  pkgs,
  secretOptions,
  ...
}:
let
  inherit (lib) mkOption types;
  inherit (config.programs.bws) profiles;
  bws = import ./package.nix { inherit pkgs; };

  # Reads and checks use the profile's settings. Only reads load its token.
  reader =
    name: profile:
    lib.getExe (
      secretOptions.command {
        name = "workbench-bws-${name}";
        runtimeInputs = [
          bws
          pkgs.coreutils
          pkgs.jq
        ];
        text = ''
          ${secretOptions.load { inherit (profile) environment; }}
          if [[ ''${1:-} == get ]]; then
              ${secretOptions.load { secrets = { inherit (profile.secrets) BWS_ACCESS_TOKEN; }; }}
          fi
          ${builtins.readFile ./bws.sh}
        '';
      }
    );

  tokenErrors = lib.concatLists (
    lib.mapAttrsToList (
      name: profile:
      let
        label = "programs.bws.profiles.${name}";
      in
      if !(profile.secrets ? BWS_ACCESS_TOKEN) then
        [ "Set ${label}.secrets.BWS_ACCESS_TOKEN." ]
      else
        lib.optional (
          (secretOptions.resolve profile.secrets.BWS_ACCESS_TOKEN).store == null
        ) "Store ${label}.secrets.BWS_ACCESS_TOKEN with a writable provider such as keyring."
    ) profiles
  );
in
{
  options.programs.bws.profiles = secretOptions.profiles "bws";

  config = lib.mkMerge [
    {
      errors = tokenErrors;
      secretProviders.bws = {
        type = types.submodule {
          options = {
            profile = mkOption {
              type = secretOptions.profileRef "bws";
              description = "BWS profile whose token reads the secret.";
            };
            id = mkOption {
              type = types.strMatching "[[:xdigit:]]{8}(-[[:xdigit:]]{4}){3}-[[:xdigit:]]{12}";
              description = "UUID of the secret.";
            };
          };
        };
        resolve =
          { profile, id, ... }:
          let
            command = reader profile.bws profiles.${profile.bws};
          in
          {
            name = "${profile.bws}/${id}";
            get = [
              command
              "get"
              id
            ];
            requires = [
              {
                secret = profiles.${profile.bws}.secrets.BWS_ACCESS_TOKEN;
                check = [
                  command
                  "check"
                  id
                ];
              }
            ];
          };
      };
    }
    (lib.mkIf config.programs.bws.enable {
      packages = [
        pkgs.bitwarden-cli
        bws
      ];
      wrappers.bws = {
        package = bws;
        passthrough = {
          variables = [ "BWS_ACCESS_TOKEN" ];
          arguments = [
            [ "--help" ]
            [ "-h" ]
            [ "help" ]
            [ "--version" ]
            [ "-V" ]
            [ "completions" ]
            [ "config" ]
          ];
        };
      };
    })
  ];
}
