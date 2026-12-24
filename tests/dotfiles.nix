{ framework, pkgs }:
let
  merge = module: (framework.evaluate { modules = [ module ]; }).lifecycle.files.dotfiles;

  groups = {
    first = pkgs.linkFarm "first" {
      ".first" = pkgs.writeText "first" "first";
      ".shared/first" = pkgs.writeText "first" "first";
    };
    second = pkgs.writeTextDir ".shared/second" "second";
  };
in
{
  merged = merge {
    dotfiles = groups;
    overrides = [
      (pkgs.linkFarm "personal" {
        ".personal" = pkgs.writeText "personal" "personal";
        ".shared/first" = pkgs.writeText "personal" "personal";
      })
      (pkgs.linkFarm "work" { ".shared/first" = pkgs.writeScript "work" "work"; })
    ];
    directories = [ "projects/example" ];
  };

  duplicate = pkgs.testers.testBuildFailure (merge {
    dotfiles = groups // {
      second = groups.first;
    };
  });
}
