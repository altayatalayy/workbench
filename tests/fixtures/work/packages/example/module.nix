{
  config,
  dependencies,
  lib,
  ...
}:
{
  config = lib.mkIf config.programs.example.enable {
    packages = [ dependencies.client ];
    systemFiles."systemd/system/example.path" = {
      source = dependencies.watch;
      activation = "enable";
    };
  };
}
