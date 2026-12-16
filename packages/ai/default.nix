{ pkgs, lifecycleHook, ... }:
[
  (lifecycleHook {
    name = "ai";
    script = ./lifecycle.sh;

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
  })
]
