pkgs:
let
  # Keep parser builds and Mason runtimes behind the project's toolchain.
  tools = with pkgs; [
    tree-sitter
    gcc

    nodejs_24
    python3
    python3Packages.pip

    unzip
    curl
    gnutar
    gzip
  ];
in
[
  (pkgs.symlinkJoin {
    name = "workbench-neovim";
    paths = [ pkgs.neovim ];
    nativeBuildInputs = [ pkgs.makeWrapper ];

    postBuild = ''
      wrapProgram "$out/bin/nvim" --suffix PATH : ${pkgs.lib.makeBinPath tools}
    '';
  })
]
