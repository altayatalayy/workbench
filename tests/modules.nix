{
  pkgs,
  framework,
  secrets,
}:
let
  inherit (pkgs) lib;
  inherit (secrets) work custom;
  inherit (framework) profiles evaluate;

  profile = definition: evaluate { modules = [ definition ]; };
  minimal = profile profiles.minimal;
  developer = profile profiles.developer;
  codex = profile framework.modules.codex;
  desktop = profile profiles.desktop;
  integrations = profile profiles.integrations;

  overrides = profile {
    imports = [ profiles.minimal ];
    programs.utilities.enable = false;
    dotfiles.git = ./fixtures;
    dotfiles.zsh = null;
  };

  position =
    name: lib.lists.findFirstIndex (hook: hook == name) (throw "Missing hook ${name}") custom.order;

  rejected = module: !(builtins.tryEval (profile module).order).success;
  invalidZsh =
    settings:
    let
      evaluated = profile { programs.zsh = settings; };
    in
    !(builtins.tryEval (builtins.deepSeq evaluated.config.programs.zsh true)).success;

  invalidPath =
    path:
    rejected {
      directories = [ path ];
    };

  hook = after: {
    script = ./fixtures/client.sh;
    inherit after;
  };

  withoutCodex =
    programs:
    let
      agent = profile {
        imports = [ framework.modules.codex ];
        inherit programs;
      };
    in
    !(agent.dotfiles ? codex);

  noHook = name: module: !(builtins.hasAttr name (profile module).config.hooks);

  invalidSecret =
    secret:
    rejected {
      imports = [ profiles.integrations ];
      programs.github.secrets.default = secret;
    };

  cases = {
    testUnsupportedPlatform = rejected { platform = "ubuntu-22.04"; };
    testIncompatibleSystem = rejected { supportedSystems.example = [ "aarch64-linux" ]; };
    testIncompatiblePackage = rejected { supportedPlatforms.example = [ "fedora" ]; };
    testInvalidRepository = rejected { apt.repositories."../unsafe" = { }; };
    testInvalidUnit = rejected { systemd.user.units."../unsafe.service" = null; };

    testMinimal = minimal.config.programs.zsh.enable;
    testMinimalWithoutDocker = !minimal.config.programs.docker.enable;
    testDeveloper = developer.config.programs.docker.enable && developer.dotfiles ? neovim;
    testDesktop = desktop.dotfiles ? alacritty && !desktop.config.programs.docker.enable;
    testIntegrations = integrations.config.programs.bws.enable;
    testDeveloperWithoutNetbird = !developer.config.programs.netbird.enable;
    testDisableProgram = !overrides.config.programs.utilities.enable;
    testOverrideDotfiles = overrides.dotfiles.git == ./fixtures;
    testDisableDotfiles = !(overrides.dotfiles ? zsh);

    testAgentGuide = codex.dotfiles ? codex && codex.config.programs.engineering-standards.enable;
    testDisableAgentGuide = withoutCodex {
      codex.disabledConfig = [ "AGENTS.md" ];
    };
    testDisableStandards = withoutCodex {
      engineering-standards.enable = false;
    };
    testDisableTmuxPlugins = noHook "tmux" {
      programs.tmux.enable = true;
      dotfiles.tmux = null;
    };
    testTerminalRecall = desktop.config.programs.recall.enable;
    testChromiumWithoutBrowser = noHook "chromium" framework.modules.chromium;
    testDisableChromium = noHook "chromium" {
      imports = [ profiles.desktop ];
      programs.chromium.enable = false;
    };

    testNoSecrets = !(integrations.outputs.apps ? secret) && !(integrations.config.hooks ? netbird);
    testDefaultSecret = builtins.elem "secret-bws" secrets.fallback.order;
    testProfileDirectory = builtins.elem "client projects" custom.config.directories;
    testProviderOrder =
      position "secret-bws" < position "netbird" && position "secret-keyring" < position "client";
    testConsumerOrder = position "netbird" < position "client";
    testMissingHook = rejected {
      hooks.a = hook [ "missing" ];
    };
    testCycle = rejected {
      hooks.a = hook [ "b" ];
      hooks.b = hook [ "a" ];
    };

    testUnknownProfile = rejected {
      programs.github.profiles.work = "unknown";
    };
    testMissingBws = rejected {
      programs.github.enable = true;
      programs.github.secrets.default = work;
    };
    testMissingProvider = invalidSecret {
      inherit (secrets) id;
    };
    testInvalidId = invalidSecret {
      bws = work.bws // {
        id = "plain-text";
      };
    };
    testAmbiguousProvider = invalidSecret (work // { keyring = "ambiguous"; });
    testUnsafeKey = invalidSecret {
      keyring = "../unsafe";
    };
    testStandaloneKeyring =
      builtins.elem "secret-keyring"
        (profile {
          programs.github.enable = true;
          programs.github.secrets.default.keyring = "gh";
        }).order;
    testNetbirdWithoutBws = rejected {
      programs.netbird.enable = true;
      programs.netbird.secrets.default = work;
    };

    testOutsideConfig = invalidZsh {
      extraConfig = [ "../outside" ];
    };
    testReservedConfig = invalidZsh {
      extraConfig = [ "history.zsh" ];
    };
    testUnknownConfig = invalidZsh {
      disabledConfig = [ "unknown.zsh" ];
    };
    testAbsoluteDirectory = invalidPath "/absolute";
    testParentDirectory = invalidPath "../escape";
    testDirectoryGlob = invalidPath "work/*";
  };

  failures = lib.runTests (
    lib.mapAttrs (_: expr: {
      inherit expr;
      expected = true;
    }) cases
  );
in
builtins.seq (lib.debug.throwTestFailures {
  inherit failures;
  description = "Workbench modules";
}) pkgs.emptyFile
