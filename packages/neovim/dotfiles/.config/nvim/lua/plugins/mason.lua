-- Project shells win. Extra fallbacks remain available on demand via :Mason.
require("mason").setup({ PATH = "append" })
require("mason-lspconfig").setup({ automatic_enable = false })
require("mason-nvim-dap").setup({ automatic_installation = false })

require("mason-tool-installer").setup({
    ensure_installed = {
        "lua-language-server",
        "stylua",
        "bash-language-server",
        "shellcheck",
        "shfmt",
    },
    run_on_start = false,
})
