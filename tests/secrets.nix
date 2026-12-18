{ framework }:
let
  inherit (framework) profiles evaluate;
  id = "12345678-1234-1234-1234-123456789abc";

  work.bws = {
    inherit id;
    account = "company";
  };

in
{
  inherit id work;
  custom = evaluate {
    modules = [
      profiles.integrations
      {
        programs.github.profiles = {
          "client projects" = "work";
          "client projects/home" = "personal";
        };
        programs.github.secrets = {
          inherit work;
          personal.keyring = "github-personal";
        };
        programs.netbird.secrets.default.bws = work.bws // {
          id = "22222222-2222-2222-2222-222222222222";
        };
        hooks.client = {
          script = ./fixtures/client.sh;
          after = [ "netbird" ];
          secrets.CLIENT_TOKEN = work;
          secrets.MIRROR_TOKEN.bws = {
            inherit id;
            account = "mirror";
          };
          secrets.LOCAL_TOKEN.keyring = "github-personal";
        };
      }
    ];
  };

  fallback = evaluate {
    modules = [
      profiles.integrations
      { programs.github.secrets.default = work; }
    ];
  };
}
