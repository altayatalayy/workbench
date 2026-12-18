import ../common.nix {
  name = "claude";
  instructions = ".claude/CLAUDE.md";
  script = ./lifecycle.sh;
}
