{
  pkgs,
  framework,
  secrets,
}:
let
  inherit (pkgs) lib;
  inherit (secrets)
    id
    work
    custom
    fallback
    ;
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
  inherit (pkgs.stdenv.hostPlatform) system;

  check = expr: {
    inherit expr;
    expected = true;
  };
  withoutCodex =
    programs:
    !(
      (profile {
        imports = [ framework.modules.codex ];
        inherit programs;
      }).dotfiles
        ? codex
    );
  invalidSecret =
    secret:
    rejected {
      imports = [ profiles.integrations ];
      programs.github.secrets.default = secret;
    };

  failures = lib.runTests {
    testMinimal = check minimal.config.programs.zsh.enable;
    testMinimalWithoutDocker = check (!minimal.config.programs.docker.enable);
    testDeveloper = check (developer.config.programs.docker.enable && developer.dotfiles ? neovim);
    testDesktop = check (desktop.dotfiles ? alacritty && !desktop.config.programs.docker.enable);
    testIntegrations = check (
      integrations.config.programs.bws.enable && !developer.config.programs.netbird.enable
    );
    testDisableProgram = check (!overrides.config.programs.utilities.enable);
    testOverrideDotfiles = check (overrides.dotfiles.git == ./fixtures);
    testDisableDotfiles = check (!(overrides.dotfiles ? zsh));

    testAgentDefaults = check (
      codex.dotfiles ? codex && codex.config.programs.engineering-standards.enable
    );
    testDisableAgentGuide = check (withoutCodex {
      codex.disabledConfig = [ "AGENTS.md" ];
    });
    testDisableStandards = check (withoutCodex {
      engineering-standards.enable = false;
    });
    testDisableTmuxPlugins = check (
      !(
        (profile {
          programs.tmux.enable = true;
          dotfiles.tmux = null;
        }).config.hooks
          ? tmux
      )
    );
    testTerminalRecall = check desktop.config.programs.recall.enable;
    testDisableChromium = check (
      !(
        (profile {
          imports = [ profiles.desktop ];
          programs.chromium.enable = false;
        }).config.hooks
          ? chromium
      )
    );

    testNoSecrets = check (
      !(integrations.outputs.apps.${system} ? secret) && !(integrations.config.hooks ? netbird)
    );
    testDefaultSecret = check (builtins.elem "secret-bws" fallback.order);
    testProfileDirectory = check (builtins.elem "client projects" custom.config.directories);
    testProviderOrder = check (
      position "secret-bws" < position "netbird" && position "secret-keyring" < position "client"
    );
    testConsumerOrder = check (position "netbird" < position "client");
    testMissingHook = check (rejected {
      hooks.a = hook [ "missing" ];
    });
    testCycle = check (rejected {
      hooks.a = hook [ "b" ];
      hooks.b = hook [ "a" ];
    });

    testUnknownProfile = check (rejected {
      programs.github.profiles.work = "unknown";
    });
    testMissingBws = check (rejected {
      programs.github.enable = true;
      programs.github.secrets.default = work;
    });
    testMissingProvider = check (invalidSecret {
      inherit id;
    });
    testInvalidId = check (invalidSecret {
      bws = work.bws // {
        id = "plain-text";
      };
    });
    testAmbiguousProvider = check (invalidSecret (work // { keyring = "ambiguous"; }));
    testUnsafeKey = check (invalidSecret {
      keyring = "../unsafe";
    });
    testStandaloneKeyring = check (
      builtins.elem "secret-keyring"
        (profile {
          programs.github.enable = true;
          programs.github.secrets.default.keyring = "gh";
        }).order
    );
    testNetbirdWithoutBws = check (rejected {
      programs.netbird.enable = true;
      programs.netbird.secrets.default = work;
    });

    testOutsideConfig = check (invalidZsh {
      extraConfig = [ "../outside" ];
    });
    testReservedConfig = check (invalidZsh {
      extraConfig = [ "history.zsh" ];
    });
    testUnknownConfig = check (invalidZsh {
      disabledConfig = [ "unknown.zsh" ];
    });
    testAbsoluteDirectory = check (invalidPath "/absolute");
    testParentDirectory = check (invalidPath "../escape");
    testDirectoryGlob = check (invalidPath "work/*");
  };
in
builtins.seq (lib.debug.throwTestFailures {
  inherit failures;
  description = "Workbench modules";
}) pkgs.emptyFile
