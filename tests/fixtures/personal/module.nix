{ lib, ... }:
{
  overrides = lib.mkBefore [ ./overrides ];
  programs.git.enable = lib.mkDefault true;
}
