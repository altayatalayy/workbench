import ../common.nix {
  name = "claude";
  instructions = ".claude/CLAUDE.md";
  installer.url = "https://claude.ai/install.sh";
  installer.hash = "sha256-LFUG0RBWC/YYu+iPZ48sKgBHyGqcZYX8hJdhILHeC0Q=";
  script = ./lifecycle.sh;
}
