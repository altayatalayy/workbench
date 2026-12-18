import ../common.nix {
  name = "copilot";
  instructions = ".copilot/copilot-instructions.md";
  script = ./lifecycle.sh;
}
