{
  pkgs,
  framework,
  secrets,
}:
let
  inherit (pkgs) lib;
  inherit (secrets) custom fromBws id;
  inherit (framework) profiles evaluate;

  profile = definition: evaluate { modules = [ definition ]; };
  minimal = profile profiles.minimal;
  developer = profile profiles.developer;
  codex = profile framework.modules.codex;
  desktop = profile profiles.desktop;
  extended =
    settings:
    (profile {
      imports = [
        profiles.desktop
        settings
      ];
    }).config;
  integrations = profile profiles.integrations;

  overrides = profile {
    imports = [ profiles.minimal ];
    programs.utilities.enable = false;
    dotfiles.git = ./fixtures;
    dotfiles.zsh = null;
  };

  position =
    name:
    lib.lists.findFirstIndex (
      hook: hook == name
    ) (throw "Missing hook ${name}") custom.config.hookOrder;

  asksForSecrets = evaluated: evaluated.config.secretScripts.automatic != "";

  # Instantiating the bundle builds every wrapper and hook, which checks each reference.
  rejected = module: !(builtins.tryEval (profile module).outputs.packages.default.drvPath).success;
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
  wrapped = evaluated: lib.any (package: package.name == "gh") evaluated.config.packages;

  accounts = settings: {
    imports = [
      profiles.integrations
      settings
    ];
    programs.bws.profiles.work.secrets.BWS_ACCESS_TOKEN.keyring.name = "bws-work";
  };
  githubToken = token: { programs.github.profiles.default.secrets.GH_TOKEN = token; };
  workToken = { config, ... }: githubToken (fromBws config.programs.bws.profiles.work.ref id);
  account = settings: (profile (accounts settings)).config.programs.github.profiles.default;
  invalidToken = token: rejected (accounts (githubToken token));
  invalidProfiles = settings: rejected (accounts settings);

  replaced =
    priority:
    account (
      { config, ... }:
      {
        imports = [ workToken ];
        programs.bws.profiles.personal.secrets.BWS_ACCESS_TOKEN.keyring.name = "bws-personal";
        programs.github.profiles.default.secrets.GH_TOKEN.bws.profile =
          priority config.programs.bws.profiles.personal.ref;
      }
    );

  cases = {
    testUnsupportedPlatform = rejected { platform = "ubuntu-18.04"; };
    testIncompatibleSystem = rejected { supportedSystems.example = [ "aarch64-linux" ]; };
    testIncompatiblePackage = rejected { supportedPlatforms.example = [ "fedora" ]; };
    testUnsupportedPackage = rejected {
      platform = "ubuntu-20.04";
      supportedPlatforms.example = [ "ubuntu-24.04" ];
    };
    testInvalidRepository = rejected { apt.repositories."../unsafe" = { }; };
    testInvalidUnit = rejected { systemd.user.units."../unsafe.service" = null; };

    testInvalidFile = rejected { systemFiles."../unsafe".source = ./fixtures/client.sh; };
    testMissingActivation = rejected {
      systemFiles."systemd/system/client.service".source = ./fixtures/client.sh;
    };
    testInvalidHook = rejected { hooks."../invalid" = hook [ ]; };

    testSudoOptIn = noHook "passwordless-sudo" { imports = builtins.attrValues profiles; };
    testSudoEnabled = !noHook "passwordless-sudo" framework.modules.passwordless-sudo;
    testSudoConflict = rejected {
      programs.passwordless-sudo.enable = true;
      systemFiles."sudoers.d/99-workbench".source = ./fixtures/client.sh;
    };

    testBackup = minimal.outputs.apps ? restore && !(integrations.outputs.apps ? restore);
    testDisableBackup =
      !(
        (profile {
          imports = [ profiles.minimal ];
          backups.zsh = lib.mkForce null;
        }).outputs.apps
          ? backup
      );
    testBackupKind = rejected {
      backups.a = {
        paths = [ "notes" ];
        save = "exit 0";
        restore = "exit 0";
      };
    };
    testBackupWithoutRestore = rejected { backups.a.save = "exit 0"; };
    testEmptyBackup = rejected { backups.a = { }; };
    testExtendBackup =
      let
        inherit (extended { backups.zsh.paths = [ "extra" ]; }) backups;
      in
      builtins.elem "extra" backups.zsh.paths && builtins.length backups.zsh.paths > 1;
    testReservedBackup = rejected { backups.all.paths = [ "notes" ]; };
    testBackupOfBackups = rejected {
      backups.a.paths = [ "disk" ];
      programs.backup.directory = "disk/backups";
    };

    testHealthchecks = desktop.config.healthchecks ? recall;
    testDisabledPackage =
      let
        inherit (extended { programs.recall.enable = false; }) healthchecks backups;
      in
      !(healthchecks ? recall || backups ? recall);
    testReplaceHealthcheck =
      (extended { healthchecks.recall.script = lib.mkForce "true"; }).healthchecks.recall.script
      == "true";
    testOmitHealthcheck =
      (extended { healthchecks.recall = lib.mkForce null; }).healthchecks.recall == null;
    testInvalidHealthcheck = rejected { healthchecks."../unsafe".script = "true"; };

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
    testInvalidTmuxPlugin = rejected {
      programs.tmux.enable = true;
      programs.tmux.plugins = [ pkgs.hello ];
    };
    testTerminalRecall = desktop.config.programs.recall.enable;
    testRecallTmux = (profile framework.modules.recall).config.programs.tmux.enable;
    testChromiumWithoutBrowser = noHook "chromium" framework.modules.chromium;
    testDisableChromium = noHook "chromium" {
      imports = [ profiles.desktop ];
      programs.chromium.enable = false;
    };

    testNoSecrets = !(integrations.outputs.apps ? secret) && !(integrations.config.hooks ? netbird);
    testHookOnlySecret =
      let
        enrollment = profile {
          imports = [ framework.modules.netbird ];
          programs.netbird.profiles.default.secrets.NETBIRD_SETUP_KEY.keyring.name = "enroll";
        };
      in
      enrollment.outputs.apps ? secret && !asksForSecrets enrollment;
    testDefaultSecret = asksForSecrets secrets.fallback;
    testProfileDirectory = builtins.elem "client projects" custom.config.directories;
    testHookOrder = position "netbird" < position "client";
    testMissingHook = rejected {
      hooks.a = hook [ "missing" ];
    };
    testSelfDependency = rejected { hooks.client = hook [ "client" ]; };
    testCycle = rejected {
      hooks.a = hook [ "b" ];
      hooks.b = hook [ "a" ];
    };

    testReference =
      builtins.fromJSON (builtins.toJSON (account workToken).secrets.GH_TOKEN) == {
        bws = {
          profile.bws = "work";
          inherit id;
        };
      };
    testLiteralReference =
      let
        literal = account (githubToken (fromBws { bws = "work"; } id));
      in
      literal.secrets.GH_TOKEN.bws.profile.bws == "work";
    testForcedReference = (replaced lib.mkForce).secrets.GH_TOKEN.bws.profile.bws == "personal";
    testOverriddenReference =
      (replaced (lib.mkOverride 80)).secrets.GH_TOKEN.bws.profile.bws == "personal";
    testExtendedProfile =
      (account (
        { lib, ... }:
        {
          imports = [ workToken ];
          config = lib.mkMerge [
            { programs.github.profiles.default.environment.MODE = "base"; }
            (lib.mkIf true {
              programs.github.profiles.default.environment.GH_HOST = "github.example";
            })
          ];
        }
      )).environment == {
        MODE = "base";
        GH_HOST = "github.example";
      };
    testUnknownProfile = invalidToken (fromBws { bws = "absent"; } id);
    testNakedProfile = invalidToken (fromBws "work" id);
    testWrongOwner = invalidProfiles (
      { config, ... }:
      githubToken (fromBws config.programs.github.profiles.default.ref id)
    );
    testWholeProfile = invalidProfiles (
      { config, ... }: githubToken (fromBws config.programs.bws.profiles.work id)
    );
    testExtraPayload = invalidProfiles (
      { config, ... }:
      githubToken (fromBws (config.programs.bws.profiles.work.ref // { github = "default"; }) id)
    );
    testRetargetedProfile = invalidProfiles {
      programs.bws.profiles.personal = { };
      programs.bws.profiles.work.ref = lib.mkForce { bws = "personal"; };
    };
    testConflictingReferences = invalidProfiles {
      imports = [
        (githubToken (fromBws { bws = "work"; } id))
        (githubToken (fromBws { bws = "personal"; } id))
      ];
      programs.bws.profiles.personal.secrets.BWS_ACCESS_TOKEN.keyring.name = "bws-personal";
    };
    testHookProfileName = rejected {
      hooks.a = hook [ ] // {
        profiles.work = { };
      };
    };

    testMissingToken = rejected {
      imports = [ profiles.integrations ];
      programs.bws.profiles.unused = { };
    };
    testReadOnlyToken = invalidProfiles (
      { config, ... }:
      {
        programs.bws.profiles.work.secrets.BWS_ACCESS_TOKEN = lib.mkForce (
          fromBws config.programs.bws.profiles.work.ref id
        );
      }
    );
    testMissingProvider = invalidToken { inherit id; };
    testInvalidId = invalidToken (fromBws { bws = "work"; } "plain-text");
    testAmbiguousProvider = invalidToken (fromBws { bws = "work"; } id // { keyring.name = "a"; });
    testUnsafeKey = invalidToken { keyring.name = "../unsafe"; };
    testStandaloneKeyring = asksForSecrets (profile {
      imports = [ framework.modules.github ];
      programs.github.profiles.default.secrets.GH_TOKEN.keyring.name = "gh";
    });

    testWrapper = wrapped custom && !(wrapped integrations);
    testDisabledWrapper =
      !(wrapped (
        profile (accounts {
          imports = [ workToken ];
          programs.github.enable = false;
        })
      ));
    testDisabledNetbird = noHook "netbird" (accounts {
      imports = [ workToken ];
      programs.netbird.enable = false;
      programs.netbird.profiles.default.secrets.NETBIRD_SETUP_KEY.keyring.name = "netbird";
    });
    testInvalidVariable = invalidProfiles {
      programs.github.profiles.default.secrets."gh-token".keyring.name = "gh";
    };
    testCredentialEnvironment = invalidProfiles {
      programs.github.profiles.default.environment.GH_TOKEN = "plain";
    };
    testSecretEnvironment = rejected {
      hooks.a = hook [ ] // {
        profiles.default = {
          secrets.API_TOKEN.keyring.name = "api";
          environment.API_TOKEN = "plain";
        };
      };
    };
    testInvalidProfileName = invalidProfiles { programs.github.profiles."two words" = { }; };
    testAmbiguousDirectory = invalidProfiles {
      programs.github.profiles.a.activation.directories = [ "projects/work" ];
      programs.github.profiles.b.activation.directories = [ "projects/work" ];
    };
    testActivationOutsideHome = invalidProfiles {
      programs.github.profiles.work.activation.directories = [ "../escape" ];
    };
    testSharedOverride = rejected {
      wrappers.a-b.package = pkgs.hello;
      wrappers.a_b.package = pkgs.hello;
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
