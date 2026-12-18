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
    hooks.claude.after = [ "codex" ];
    hooks.copilot.after = [ "claude" ];
  };
  chromium = profile [ "chromium" ] { programs.chromium.defaultBrowser = true; };
  browserOff = profile [ "chromium" ] { };
  recall = profile [ "recall" ] { };
  neovim = profile [ "neovim" ] { };
  tmux = profile [ "tmux" ] { hooks.tmux.runtimeEnv = lib.mkForce { }; };
}
