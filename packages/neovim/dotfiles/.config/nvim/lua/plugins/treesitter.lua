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
if vim.env.WORKBENCH_SYNC then
    ts.install(parsers):wait(300000)
    if vim.env.WORKBENCH_SYNC == "update" then
        ts.update(parsers):wait(300000)
    end
else
    ts.install(parsers)
end
