local dap = require("dap")
local dapui = require("dapui")

dapui.setup()

local codelldb_bin = vim.fn.exepath("codelldb")

if codelldb_bin ~= "" then
    dap.adapters.codelldb = {
        type = "server",
        port = "${port}",
        executable = {
            command = codelldb_bin,
            args = { "--port", "${port}" },
            detached = false,
        },
    }

    dap.configurations.c = {
        {
            name = "Launch file",
            type = "codelldb",
            request = "launch",
            program = function()
                return vim.fn.input("Path to executable: ", vim.fn.getcwd() .. "/", "file")
            end,
            cwd = "${workspaceFolder}",
            stopOnEntry = false,
        },
    }

    dap.configurations.cpp = dap.configurations.c
    dap.configurations.rust = dap.configurations.c
end

local debugpy_path = vim.fn.exepath("debugpy-adapter")
if debugpy_path ~= "" then
    dap.adapters.python = {
        type = "executable",
        command = debugpy_path,
    }

    dap.configurations.python = {
        {
            type = "python",
            request = "launch",
            name = "Launch file",
            program = "${file}",
            console = "integratedTerminal",
            justMyCode = false,
        },
    }
end

local delve_path = vim.fn.exepath("dlv")
if delve_path ~= "" then
    dap.adapters.go = {
        type = "server",
        port = "${port}",
        executable = {
            command = delve_path,
            args = { "dap", "-l", "127.0.0.1:${port}" },
        },
    }

    dap.configurations.go = {
        {
            type = "go",
            name = "Debug file",
            request = "launch",
            program = "${file}",
        },
        {
            type = "go",
            name = "Debug package",
            request = "launch",
            program = "${fileDirname}",
        },
        {
            type = "go",
            name = "Debug test",
            request = "launch",
            mode = "test",
            program = "${file}",
        },
    }
end

-- Event payloads are not layout arguments for dapui.
local function show_debugger()
    dapui.open()
end

local function hide_debugger()
    dapui.close()
end

dap.listeners.before.attach.dapui_config = show_debugger
dap.listeners.before.launch.dapui_config = show_debugger
dap.listeners.before.event_terminated.dapui_config = hide_debugger
dap.listeners.before.event_exited.dapui_config = hide_debugger
