{
  lib,
  config,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.programs.fonts.enable {
    packages = with pkgs; [
      nerd-fonts.hack
    ];

    healthchecks.fonts = {
      runtimeInputs = [ pkgs.fontconfig ];
      script = ''
        export FONTCONFIG_FILE=${pkgs.fontconfig.out}/etc/fonts/fonts.conf
        font=$(XDG_DATA_DIRS="$WORKBENCH/share" fc-match --format='%{file}' 'Hack Nerd Font')
        [[ $font == */HackNerdFont* ]] || fail "Found $font instead of Hack Nerd Font."
      '';
    };
  };
}
