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
    profile {
      imports = [
        profiles.desktop
        settings
      ];
    };
  integrations = profile profiles.integrations;

  overrides = profile {
    imports = [ profiles.minimal ];
    programs.utilities.enable = false;
    dotfiles.git = ./fixtures;
    dotfiles.zsh = null;
  };

  asksForSecrets = config: config.lifecycle.files ? secrets;

  # Instantiating the bundle builds every wrapper and hook, which checks each reference.
  builds = module: (builtins.tryEval (profile module).outputs.packages.default.drvPath).success;

  # The valid value proves that the setting works, so nothing else rejects the invalid values.
  onlyAccepts =
    {
      setting,
      valid,
      invalid,
    }:
    builds (setting valid) && !lib.any (value: builds (setting value)) invalid;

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

  noHook = name: module: !(builtins.hasAttr name (profile module).hooks);
  wrapped = config: lib.any (package: package.name == "gh") config.packages;

  accounts = settings: {
    imports = [
      profiles.integrations
      settings
    ];
    programs.bws.profiles.work.secrets.BWS_ACCESS_TOKEN.keyring.name = "bws-work";
  };
  twoTokens =
    settings:
    accounts {
      imports = [ settings ];
      programs.bws.profiles.personal.secrets.BWS_ACCESS_TOKEN.keyring.name = "bws-personal";
    };
  githubToken = token: { programs.github.profiles.default.secrets.GH_TOKEN = token; };
  workToken = { config, ... }: githubToken (fromBws config.programs.bws.profiles.work.ref id);
  account = settings: (profile (accounts settings)).programs.github.profiles.default;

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
    testPlatform = onlyAccepts {
      setting = platform: { inherit platform; };
      valid = "ubuntu-20.04";
      invalid = [ "ubuntu-18.04" ];
    };
    testSupportedPlatforms = onlyAccepts {
      setting = platforms: {
        platform = "ubuntu-20.04";
        supportedPlatforms.example = platforms;
      };
      valid = [ "ubuntu-20.04" ];
      invalid = [
        [ "ubuntu-24.04" ]
        [ "fedora" ]
      ];
    };
    testSupportedSystems = onlyAccepts {
      setting = systems: { supportedSystems.example = systems; };
      valid = [ "x86_64-linux" ];
      invalid = [ [ "aarch64-linux" ] ];
    };

    testDirectoryPath = onlyAccepts {
      setting = path: { directories = [ path ]; };
      valid = "work/client projects";
      invalid = [
        "/absolute"
        "../escape"
        "work/*"
      ];
    };
    testExtraConfig = onlyAccepts {
      setting = file: {
        programs.zsh.enable = true;
        programs.zsh.extraConfig = [ file ];
      };
      valid = "personal.zsh";
      invalid = [
        "../outside"
        "history.zsh"
      ];
    };
    testDisabledConfig = onlyAccepts {
      setting = file: {
        programs.zsh.enable = true;
        programs.zsh.disabledConfig = [ file ];
      };
      valid = "prompt.zsh";
      invalid = [ "unknown.zsh" ];
    };
    testTmuxPlugin = onlyAccepts {
      setting = plugin: {
        programs.tmux.enable = true;
        programs.tmux.plugins = [ plugin ];
      };
      valid = pkgs.tmuxPlugins.sensible;
      invalid = [ pkgs.hello ];
    };

    testRepositoryName = onlyAccepts {
      setting = name: {
        ubuntu.apt.repositories.${name} = {
          source = ../packages/docker/docker.sources;
          key.url = "https://example.com/key";
          key.hash = lib.fakeHash;
        };
      };
      valid = "example";
      invalid = [ "../unsafe" ];
    };
    testBareRepositories = onlyAccepts {
      setting = bare: {
        programs.repositories = {
          enable = true;
          inherit bare;
        };
      };
      valid."projects/repos" = [
        "https://example.com/team/tool.git"
        "git@example.com:team/other"
      ];
      invalid = [
        { "../escape" = [ "https://example.com/team/tool.git" ]; }
        { "projects/repos" = [ "tool" ]; }
        {
          "projects/repos" = [
            "https://example.com/team/tool.git"
            "https://example.com/fork/tool.git"
          ];
        }
        {
          "projects/repos" = [ "https://example.com/team/tool.git" ];
          "projects/forks" = [ "https://example.com/fork/tool.git" ];
        }
      ];
    };
    testUnitName = onlyAccepts {
      setting = name: { systemd.user.units.${name} = null; };
      valid = "example.service";
      invalid = [ "../unsafe.service" ];
    };
    testFilePath = onlyAccepts {
      setting = path: { systemFiles.${path}.source = ./fixtures/client.sh; };
      valid = "example.conf";
      invalid = [ "../unsafe" ];
    };
    testUnitActivation = onlyAccepts {
      setting = activation: {
        systemFiles."systemd/system/client.service" = {
          source = ./fixtures/client.sh;
          inherit activation;
        };
      };
      valid = "enable";
      invalid = [ null ];
    };
    testSudoPolicyPath = onlyAccepts {
      setting = path: {
        programs.passwordless-sudo.enable = true;
        systemFiles.${path}.source = ./fixtures/client.sh;
      };
      valid = "sudoers.d/other";
      invalid = [ "sudoers.d/99-workbench" ];
    };

    testHookName = onlyAccepts {
      setting = name: { hooks.${name} = hook [ ]; };
      valid = "example";
      invalid = [ "../unsafe" ];
    };
    testHookDependencies = onlyAccepts {
      setting = hooks: { inherit hooks; };
      valid = {
        a = hook [ ];
        b = hook [ "a" ];
      };
      invalid = [
        { a = hook [ "missing" ]; }
        { a = hook [ "a" ]; }
        {
          a = hook [ "b" ];
          b = hook [ "a" ];
        }
      ];
    };
    testHookEnvironment = onlyAccepts {
      setting = variable: {
        hooks.a = hook [ ] // {
          secrets.API_TOKEN.keyring.name = "api";
          environment.${variable} = "plain";
        };
      };
      valid = "API_HOST";
      invalid = [ "API_TOKEN" ];
    };
    testHealthcheckName = onlyAccepts {
      setting = name: { healthchecks.${name}.script = "true"; };
      valid = "example";
      invalid = [ "../unsafe" ];
    };

    testBackupKind = onlyAccepts {
      setting = job: { backups.a = job; };
      valid.scripts = {
        save = "exit 0";
        restore = "exit 0";
      };
      invalid = [
        { }
        { scripts.save = "exit 0"; }
        {
          paths = [ "notes" ];
          scripts = {
            save = "exit 0";
            restore = "exit 0";
          };
        }
      ];
    };
    testBackupName = onlyAccepts {
      setting = name: { backups.${name}.paths = [ "notes" ]; };
      valid = "notes";
      invalid = [ "all" ];
    };
    testBackupDirectory = onlyAccepts {
      setting = directory: {
        backups.a.paths = [ "disk" ];
        programs.backup = { inherit directory; };
      };
      valid = "other/backups";
      invalid = [ "disk/backups" ];
    };

    testToken = onlyAccepts {
      setting = token: accounts (githubToken token);
      valid = fromBws { bws = "work"; } id;
      invalid = [
        { inherit id; }
        (fromBws "work" id)
        (fromBws { bws = "absent"; } id)
        (fromBws { bws = "work"; } "plain-text")
        (fromBws { bws = "work"; } id // { keyring.name = "a"; })
        { keyring.name = "../unsafe"; }
      ];
    };
    testProfileReference = onlyAccepts {
      setting =
        reference: accounts ({ config, ... }: githubToken (fromBws (reference config.programs) id));
      valid = programs: programs.bws.profiles.work.ref;
      invalid = [
        (programs: programs.bws.profiles.work)
        (programs: programs.bws.profiles.work.ref // { github = "default"; })
        (programs: programs.github.profiles.default.ref)
      ];
    };
    testReadOnlyReference = onlyAccepts {
      setting =
        profile:
        twoTokens {
          imports = [ workToken ];
          programs.bws.profiles.work = profile;
        };
      valid = { };
      invalid = [ { ref = lib.mkForce { bws = "personal"; }; } ];
    };
    testConflictingReferences = onlyAccepts {
      setting =
        profile:
        twoTokens {
          imports = [
            workToken
            (githubToken (fromBws { bws = profile; } id))
          ];
        };
      valid = "work";
      invalid = [ "personal" ];
    };
    testBwsToken = onlyAccepts {
      setting = secrets: accounts { programs.bws.profiles.other = { inherit secrets; }; };
      valid.BWS_ACCESS_TOKEN.keyring.name = "bws-other";
      invalid = [
        { }
        { BWS_ACCESS_TOKEN = fromBws { bws = "work"; } id; }
      ];
    };

    testProfileName = onlyAccepts {
      setting = name: accounts { programs.github.profiles.${name} = { }; };
      valid = "work";
      invalid = [ "two words" ];
    };
    testSecretVariable = onlyAccepts {
      setting =
        name:
        accounts {
          programs.github.profiles.default.secrets.${name}.keyring.name = "gh";
        };
      valid = "GH_TOKEN";
      invalid = [ "gh-token" ];
    };
    testProfileEnvironment = onlyAccepts {
      setting =
        name:
        accounts {
          programs.github.profiles.default.environment.${name} = "plain";
        };
      valid = "GH_HOST";
      invalid = [ "GH_TOKEN" ];
    };
    testActivationDirectory = onlyAccepts {
      setting =
        path:
        accounts {
          programs.github.profiles.a.activation.directories = [ "projects/work" ];
          programs.github.profiles.b.activation.directories = [ path ];
        };
      valid = "projects/other";
      invalid = [
        "projects/work"
        "../escape"
      ];
    };
    testWrapperName = onlyAccepts {
      setting =
        name:
        { secretOptions, ... }:
        let
          names = [
            "a-b"
            name
          ];
        in
        {
          options.programs = lib.genAttrs names (owner: {
            profiles = secretOptions.profiles owner;
          });
          config.wrappers = lib.genAttrs names (_: {
            package = pkgs.hello;
          });
        };
      valid = "other";
      invalid = [ "a_b" ];
    };

    testSudoOptIn = noHook "passwordless-sudo" { imports = builtins.attrValues profiles; };
    testSudoEnabled = !noHook "passwordless-sudo" framework.modules.passwordless-sudo;
    testBackup = minimal.outputs.apps ? restore && !(integrations.outputs.apps ? restore);
    testDisableBackup =
      !(
        (profile {
          imports = [ profiles.minimal ];
          backups.zsh = lib.mkForce null;
        }).outputs.apps
          ? backup
      );
    testExtendBackup =
      let
        inherit (extended { backups.zsh.paths = [ "extra" ]; }) backups;
      in
      builtins.elem "extra" backups.zsh.paths && builtins.length backups.zsh.paths > 1;
    testHealthchecks = desktop.healthchecks ? recall;
    testDisabledPackage =
      let
        inherit (extended { programs.recall.enable = false; }) healthchecks backups;
      in
      !(healthchecks ? recall || backups ? recall);
    testReplaceHealthcheck =
      (extended { healthchecks.recall.script = lib.mkForce "true"; }).healthchecks.recall.script
      == "true";
    testOmitHealthcheck =
      !((extended { healthchecks.recall = lib.mkForce null; }).healthchecks ? recall);
    testMinimal = minimal.programs.zsh.enable;
    testMinimalWithoutDocker = !minimal.programs.docker.enable;
    testDeveloper = developer.programs.docker.enable && developer.dotfiles ? neovim;
    testDesktop = desktop.dotfiles ? alacritty && !desktop.programs.docker.enable;
    testIntegrations = integrations.programs.bws.enable;
    testDeveloperWithoutNetbird = !developer.programs.netbird.enable;
    testDisableProgram = !overrides.programs.utilities.enable;
    testOverrideDotfiles = overrides.dotfiles.git == ./fixtures;
    testDisableDotfiles = !(overrides.dotfiles ? zsh);

    testAgentGuide = codex.dotfiles ? codex && codex.programs.engineering-standards.enable;
    testDisableAgentGuide = withoutCodex {
      codex.disabledConfig = [ "AGENTS.md" ];
    };
    testDisableStandards = withoutCodex {
      engineering-standards.enable = false;
    };
    testTerminalRecall = desktop.programs.recall.enable;
    testRecallTmux = (profile framework.modules.recall).programs.tmux.enable;
    testChromiumWithoutBrowser = noHook "chromium" framework.modules.chromium;
    testDisableChromium = noHook "chromium" {
      imports = [ profiles.desktop ];
      programs.chromium.enable = false;
    };

    testNoSecrets = !(integrations.outputs.apps ? secret) && !(integrations.hooks ? netbird);
    testHookOnlySecret =
      let
        enrollment = profile {
          imports = [ framework.modules.netbird ];
          programs.netbird.profiles.default.secrets.NETBIRD_SETUP_KEY.keyring.name = "enroll";
        };
      in
      enrollment.outputs.apps ? secret && !asksForSecrets enrollment;
    testDefaultSecret = asksForSecrets secrets.fallback;
    testProfileDirectory = builtins.elem "client projects" custom.directories;
    testReference =
      builtins.fromJSON (builtins.toJSON (account workToken).secrets.GH_TOKEN) == {
        bws = {
          profile.bws = "work";
          inherit id;
        };
      };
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
