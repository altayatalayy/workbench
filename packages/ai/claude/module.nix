import ../common.nix {
  name = "claude";
  instructions = ".claude/CLAUDE.md";
  installer = "https://claude.ai/install.sh";
}
