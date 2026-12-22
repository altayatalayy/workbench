local parsers = {
    "astro",
    "bash",
    "c",
    "cpp",
    "css",
    "go",
    "html",
    "javascript",
    "jsdoc",
    "json",
    "lua",
    "markdown",
    "markdown_inline",
    "python",
    "query",
    "regex",
    "rust",
    "terraform",
    "toml",
    "tsx",
    "typescript",
    "vim",
    "vimdoc",
    "yaml",
    "zig",
}

local ts = require("nvim-treesitter")
local installation = ts.install(parsers)
if vim.env.WORKBENCH_SYNC then
    assert(installation:wait(300000), "Cannot install every parser.")
end
