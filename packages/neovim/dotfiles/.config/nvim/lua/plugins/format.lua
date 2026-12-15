local function web(bufnr)
    if vim.fs.root(bufnr, { "biome.json", "biome.jsonc" }) then
        return { "biome", "prettierd", stop_after_first = true }
    end
    return { "prettierd", "biome", stop_after_first = true }
end

require("conform").setup({
    formatters_by_ft = {
        astro = { "prettierd" },
        bash = { "shfmt" },
        c = { "clang-format" },
        cpp = { "clang-format" },
        css = web,
        go = { "goimports", "gofumpt" },
        html = { "prettierd" },
        javascript = web,
        javascriptreact = web,
        json = web,
        lua = { "stylua" },
        nix = { "nixfmt" },
        cmake = { "cmake_format" },
        markdown = { "prettierd" },

        python = function(bufnr)
            local config = vim.fs.find({ "ruff.toml", ".ruff.toml", "pyproject.toml" }, {
                path = vim.fs.dirname(vim.api.nvim_buf_get_name(bufnr)),
                upward = true,
            })[1]

            if
                config
                and (
                    vim.fs.basename(config) ~= "pyproject.toml"
                    or table.concat(vim.fn.readfile(config), " "):find("%[tool%.ruff")
                )
            then
                return { "ruff_format", "black", stop_after_first = true }
            end
            return { "black", "ruff_format", stop_after_first = true }
        end,

        rust = { "rustfmt" },
        sh = { "shfmt" },
        terraform = { "terraform_fmt" },
        typescript = web,
        typescriptreact = web,
        yaml = { "prettierd" },
        zig = { "zigfmt" },
    },

    format_on_save = function(bufnr)
        local disable_filetypes = { c = true, cpp = true }
        return {
            timeout_ms = 1000,
            lsp_format = disable_filetypes[vim.bo[bufnr].filetype] and "never" or "fallback",
        }
    end,
})
