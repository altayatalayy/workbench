{
  framework,
  lib,
}:
let
  # Keep the real hook generators and let the test supply external commands on PATH.
  profile =
    names: settings:
    (framework.evaluate {
      modules = map (name: framework.modules.${name}) names ++ [
        {
          programs.security-updates.enable = false;
          hooks = lib.genAttrs names (_: {
            runtimeInputs = lib.mkForce [ ];
          });
        }
        settings
      ];
    }).lifecycle.generation;
in
{
  ai = profile [ "codex" "claude" "copilot" ] {
    hooks.claude.after = [ "codex" ];
    hooks.copilot.after = [ "claude" ];
  };
  chromium = profile [ "chromium" ] { programs.chromium.defaultBrowser = true; };
  recall = profile [ "recall" ] { };
  neovim = profile [ "neovim" ] { };
  repositories = profile [ "repositories" ] {
    programs.repositories.bare."client projects/repos" = [
      "https://example.com/team/new.git"
      "https://example.com/team/old.git"
    ];
  };
  trust = profile [ "direnv" ] {
    programs.direnv.trustedDirectories = [ "client projects/team" ];
  };
}
