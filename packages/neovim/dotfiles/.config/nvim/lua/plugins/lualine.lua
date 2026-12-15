local lualine = require("lualine")

-- Neovim clears the recording register after RecordingLeave callbacks return.
vim.api.nvim_create_autocmd({ "RecordingEnter", "RecordingLeave" }, {
    callback = function()
        vim.schedule(function()
            lualine.refresh({ place = { "statusline" } })
        end)
    end,
})

lualine.setup({
    options = {
        icons_enabled = true,
        theme = "rose-pine",
        section_separators = { left = "", right = "" },
        component_separators = { left = "", right = "" },
        disabled_filetypes = {},
        globalstatus = true,
    },

    sections = {
        lualine_a = {
            {
                "mode",
                fmt = function(str)
                    local value = vim.fn.reg_recording()
                    if value == "" then
                        return str
                    end
                    return "Recording @" .. value
                end,
            },
        },
        lualine_b = { "branch" },
        lualine_c = {
            {
                "filename",
                file_status = true,
                path = 0,
            },
        },

        lualine_x = {
            {
                "diagnostics",
                sources = { "nvim_diagnostic" },
                symbols = {
                    error = " ",
                    warn = " ",
                    info = " ",
                    hint = " ",
                },
            },
            "encoding",
            "filetype",
        },
        lualine_y = { "progress" },
        lualine_z = { "location" },
    },

    inactive_sections = {
        lualine_a = {},
        lualine_b = {},
        lualine_c = {
            {
                "filename",
                file_status = true,
                path = 1,
            },
        },
        lualine_x = { "location" },
        lualine_y = {},
        lualine_z = {},
    },
    tabline = {},
})
