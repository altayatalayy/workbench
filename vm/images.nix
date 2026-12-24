# Ubuntu deletes old daily builds. The release folder keeps every build.
{ pkgs, platforms }:
let
  image =
    platform:
    { date, hash }:
    let
      inherit (platforms.releases.${platform}) codename;
      folder = "https://cloud-images.ubuntu.com/releases/${codename}/release-${date}";
    in
    pkgs.fetchurl {
      url = "${folder}/${platform}-server-cloudimg-amd64.img";
      inherit hash;
    };
in
builtins.mapAttrs image {
  "ubuntu-20.04" = {
    date = "20250624";
    hash = "sha256-GPKXfXff6ht0ruFFM70hw094kTnpScVwI7c2SJS35ek=";
  };
  "ubuntu-22.04" = {
    date = "20261213";
    hash = "sha256-O3iPgmGzMuzaBzquLT7tRYtUqCRHnARaSQK8SGGTIUM=";
  };
  "ubuntu-24.04" = {
    date = "20261213";
    hash = "sha256-zoqs/FHcomKO34eQEzbyHQRDu5lh2FI+cn8z12wsd+I=";
  };
  "ubuntu-26.04" = {
    date = "20261212";
    hash = "sha256-PerGNmt6s6Lwxg6WKSNi7HB+okXIpdPL3/AvWvqm8cA=";
  };
}
