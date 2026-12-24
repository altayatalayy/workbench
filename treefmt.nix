# Settings of nix fmt. Linters only report problems.
{ pkgs, ... }:
let
  zsh-syntax = pkgs.writeShellApplication {
    name = "zsh-syntax";
    runtimeInputs = [ pkgs.zsh ];
    text = ''
      for file in "$@"; do
          zsh -fn "$file"
      done
    '';
  };
in
{
  runtimeInputs = with pkgs; [
    deadnix
    editorconfig-checker
    markdownlint-cli2
    nixfmt
    shellcheck
    shfmt
    stylua
    taplo
    yamllint
    zsh-syntax
  ];

  settings = {
    formatter = {
      nixfmt = {
        command = "nixfmt";
        includes = [ "*.nix" ];
      };
      shfmt = {
        command = "shfmt";
        options = [ "--write" ];
        includes = [ "*.sh" ];
      };
      stylua = {
        command = "stylua";
        includes = [ "*.lua" ];
      };
      taplo = {
        command = "taplo";
        options = [ "fmt" ];
        includes = [ "*.toml" ];
      };

      deadnix = {
        command = "deadnix";
        options = [ "--fail" ];
        includes = [ "*.nix" ];
      };
      editorconfig = {
        command = "editorconfig-checker";
        # The formatters choose the indentation.
        options = [ "--disable-indent-size" ];
        includes = [ "*" ];
        excludes = [ "flake.lock" ];
      };
      markdownlint = {
        command = "markdownlint-cli2";
        includes = [ "*.md" ];
      };
      shellcheck = {
        command = "shellcheck";
        includes = [ "*.sh" ];
      };
      yamllint = {
        command = "yamllint";
        options = [ "--strict" ];
        includes = [
          "*.yaml"
          "*.yml"
        ];
      };
      zsh = {
        command = "zsh-syntax";
        includes = [ "packages/zsh/dotfiles/**" ];
      };
    };
  };
}
