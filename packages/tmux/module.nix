{
  fragments,
  config,
  pkgs,
  lib,
  utils,
  ...
}:
let
  inherit (config.programs.tmux) plugins;

  # Plugins run as shell scripts inside the tmux server.
  tools = with pkgs; [
    bash
    coreutils
    gawk
    gnugrep
    gnused
    wl-clipboard
    xclip
  ];

  tmux = pkgs.symlinkJoin {
    name = "workbench-tmux";
    paths = [ pkgs.tmux ];
    nativeBuildInputs = [ pkgs.makeWrapper ];

    postBuild = ''
      wrapProgram "$out/bin/tmux" --suffix PATH : ${pkgs.lib.makeBinPath tools}
    '';
  };

  # The profile path keeps key bindings of a running server valid after an upgrade.
  loadPlugin = plugin: ''
    run-shell "$WORKBENCH${lib.removePrefix "${plugin}" plugin.rtp}"
  '';

  dotfiles = fragments.compose {
    name = "tmux";
    settings = config.programs.tmux;
    entry = "tmux.conf";
    defaults = [
      ./dotfiles/.config/tmux/general.conf
      ./dotfiles/.config/tmux/bindings.conf
      ./dotfiles/.config/tmux/appearance.conf
      ./dotfiles/.config/tmux/status.conf
    ];
    render =
      files:
      let
        load = lib.concatMapStrings (file: ''
          source-file "~/.config/tmux/${file}"
        '');
        # Plugins read options from the other files, but overwrite the settings in this one.
        afterPlugins = lib.partition (file: file == "status.conf") files;
      in
      pkgs.writeText "tmux.conf" (
        load afterPlugins.wrong + lib.concatMapStrings loadPlugin plugins + load afterPlugins.right
      );
  };
in
{
  options.programs.tmux = dotfiles.options // {
    plugins = lib.mkOption {
      type = lib.types.listOf (lib.types.addCheck lib.types.package (plugin: plugin ? rtp));
      default = with pkgs.tmuxPlugins; [
        sensible
        yank
        prefix-highlight
        rose-pine
      ];
      description = "Packages from pkgs.tmuxPlugins, loaded in order.";
    };
  };

  config = lib.mkIf config.programs.tmux.enable {
    programs.zsh.enable = true;

    packages = [ tmux ] ++ plugins;
    dotfiles.tmux = dotfiles.package;

    # The first client starts the server through systemd, so the server gets the session
    # environment instead of the environment of whichever program connected first.
    systemd.user = {
      packages = [ (utils.userUnits ./systemd { tmux = "${tmux}/bin/tmux"; }) ];
      units = {
        "tmux.socket" = "sockets.target";
        "tmux.service" = null;
      };
    };
  };
}
