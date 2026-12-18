{
  framework,
  lib,
}:
let
  vendor = after: {
    inherit after;
    profiles.default.environment.INSTALLER = lib.mkForce "${./fixtures/vendor.sh}";
  };

  # Keep the real hook generators and let the test supply external commands on PATH.
  profile =
    names: settings:
    (framework.evaluate {
      modules = map (name: framework.modules.${name}) names ++ [
        {
          hooks = lib.genAttrs names (_: {
            runtimeInputs = lib.mkForce [ ];
          });
        }
        settings
      ];
    }).generation;
in
{
  ai = profile [ "codex" "claude" "copilot" ] {
    hooks.codex = vendor [ ];
    hooks.claude = vendor [ "codex" ];
    hooks.copilot = vendor [ "claude" ];
  };
  chromium = profile [ "chromium" ] { programs.chromium.defaultBrowser = true; };
  recall = profile [ "recall" ] { };
  neovim = profile [ "neovim" ] { };
  tmux = profile [ "tmux" ] { hooks.tmux.profiles.default.environment = lib.mkForce { }; };
}
