{ pkgs, script }:
{
  script = builtins.readFile ./common.sh + builtins.readFile script;

  # The vendor installers and updaters call these tools.
  runtimeInputs = with pkgs; [
    bash
    curl
    findutils
    gawk
    gnugrep
    gnused
    gnutar
    gzip
    jq
    procps
    util-linux
    zstd
  ];
}
