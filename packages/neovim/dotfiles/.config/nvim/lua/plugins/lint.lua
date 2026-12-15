local lint = require("lint")

lint.linters_by_ft = {
    bash = { "shellcheck" },
    javascript = { "eslint_d" },
    javascriptreact = { "eslint_d" },
    markdown = { "markdownlint-cli2" },
    python = { "ruff" },
    sh = { "shellcheck" },
    typescript = { "eslint_d" },
    typescriptreact = { "eslint_d" },
    cpp = { "clangtidy" },
    c = { "clangtidy" },
    yaml = { "yamllint" },
}

local lint_augroup = vim.api.nvim_create_augroup("nvim_lint", { clear = true })

vim.api.nvim_create_autocmd({ "BufEnter", "BufWritePost", "InsertLeave" }, {
    group = lint_augroup,
    callback = function()
        for _, name in ipairs(lint.linters_by_ft[vim.bo.filetype] or {}) do
            local cmd = lint.linters[name].cmd
            if type(cmd) == "function" then
                cmd = cmd()
            end

            if vim.fn.executable(cmd) == 1 then
                lint.try_lint(name)
            end
        end
    end,
})
