-- Project shells win. Extra fallbacks remain available on demand via :Mason.
require("mason").setup({ PATH = "append" })
require("mason-lspconfig").setup({ automatic_enable = false })
require("mason-nvim-dap").setup({ automatic_installation = false })

local tools = {
    "lua-language-server",
    "stylua",
    "bash-language-server",
    "shellcheck",
    "shfmt",
}
require("mason-tool-installer").setup({ ensure_installed = tools, run_on_start = false })

-- The lifecycle hook records these tools so that uninstalling keeps on-demand ones.
return tools
