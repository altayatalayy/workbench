import ../common.nix {
  name = "codex";
  instructions = ".codex/AGENTS.md";
  installer.url = "https://chatgpt.com/codex/install.sh";
  installer.hash = "sha256-obMGziNBR3630TlAVZNgIOLh4oie8COBsiZbV7N7mR0=";
  script = ./lifecycle.sh;
}
