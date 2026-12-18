{
  framework,
  lib,
  system,
}:
let
  # Keep the real hook generators and let the test supply external commands on PATH.
  profile =
    names: settings:
    (framework.lib.mkWorkbench {
      modules = map (name: framework.modules.${name}) names ++ [
        {
          hooks = lib.genAttrs names (_: {
            runtimeInputs = lib.mkForce [ ];
          });
        }
        settings
      ];
    }).packages.${system}.default;
in
{
  ai = profile [ "codex" "claude" "copilot" ] {
    hooks.claude.after = [ "codex" ];
    hooks.copilot.after = [ "claude" ];
  };
  codex = profile [ "codex" ] { };
  chromium = profile [ "chromium" ] { programs.chromium.defaultBrowser = true; };
  browserOff = profile [ "chromium" ] { };
  recall = profile [ "recall" ] { };
  neovim = profile [ "neovim" ] { };
  tmux = profile [ "tmux" ] { hooks.tmux.runtimeEnv = lib.mkForce { }; };
}
