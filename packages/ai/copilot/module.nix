import ../common.nix {
  name = "copilot";
  instructions = ".copilot/copilot-instructions.md";
  installer.url = "https://gh.io/copilot-install";
  installer.hash = "sha256-AO/MLhlvB5PQl5NdYjAGL8ZugkfcATNNKsPq5OJqHH8=";
  script = ./lifecycle.sh;
}
