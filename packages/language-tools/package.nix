{ pkgs }:
let
  inherit (pkgs) lib;

  # The daemon keeps its state beside ESLint, which is read-only for the bundled copy.
  # Skip projects without their own ESLint instead of failing to start.
  eslint_d = pkgs.writeShellScriptBin "eslint_d" ''
    export ESLINT_D_MISS="''${ESLINT_D_MISS:-ignore}"
    exec ${lib.getExe pkgs.eslint_d} "$@"
  '';

  # List each command. Some packages, such as gotools, include others that would shadow
  # unrelated programs.
  languageServers = {
    inherit (pkgs)
      bash-language-server
      gopls
      lua-language-server
      marksman
      nixd
      rust-analyzer
      tailwindcss-language-server
      terraform-ls
      vtsls
      yaml-language-server
      zls
      ;
    astro-ls = pkgs.astro-language-server;
    basedpyright-langserver = pkgs.basedpyright;
    clangd = pkgs.clang-tools;
    vscode-css-language-server = pkgs.vscode-langservers-extracted;
    vscode-html-language-server = pkgs.vscode-langservers-extracted;
  };

  formattersAndLinters = {
    inherit eslint_d;
    inherit (pkgs)
      black
      cmake-format
      gofumpt
      markdownlint-cli2
      nixfmt
      prettierd
      ruff
      rustfmt
      shellcheck
      shfmt
      stylua
      yamllint
      ;
    clang-format = pkgs.clang-tools;
    clang-tidy = pkgs.clang-tools;
    goimports = pkgs.gotools;
  };

  debugAdapters = {
    debugpy-adapter = pkgs.python3Packages.debugpy;
    dlv = pkgs.delve;
  };

  lldb = pkgs.vscode-extensions.vadimcn.vscode-lldb;
  commands =
    lib.mapAttrs (name: package: lib.getExe' package name) (
      languageServers // formattersAndLinters // debugAdapters
    )
    // {
      codelldb = "${lldb}/share/vscode/extensions/vadimcn.vscode-lldb/adapter/codelldb";
    };
in
pkgs.runCommandLocal "language-tools" { } ''
  mkdir --parents "$out/bin"
  ${lib.concatMapAttrsStringSep "\n" (name: path: ''
    if [[ ! -x ${path} ]]; then
        echo 'error: Missing ${name}. Update packages/language-tools/package.nix.' >&2
        exit 1
    fi
    ln --symbolic ${path} "$out/bin/${name}"
  '') commands}
''
