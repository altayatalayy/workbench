{ pkgs }:
let
  merge =
    settings:
    import ../lifecycle/dotfiles.nix (
      {
        inherit pkgs;
        overrides = [ ];
        directories = [ ];
      }
      // settings
    );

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
    inherit groups;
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
    groups = groups // {
      second = groups.first;
    };
  });
}
