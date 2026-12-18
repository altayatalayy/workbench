import ../common.nix {
  name = "codex";
  instructions = ".codex/AGENTS.md";
  script = ./lifecycle.sh;
}
