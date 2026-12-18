-- Run from the config root with nvim --headless -u NONE -l tests/appearance.lua
-- Use a real TUI so Neovim's own OSC 11 handler participates in the test.
if vim.env.NVIM_APPEARANCE_TEST then
    vim.opt.rtp:prepend(vim.fn.getcwd())
    require("ide.appearance").setup()
    vim.fn.timer_start(25, function()
        vim.fn.writefile({ vim.o.background }, vim.env.NVIM_APPEARANCE_TEST)
    end, { ["repeat"] = -1 })
    return
end

local root = vim.fn.tempname()
local theme = root .. "/tool-theme/"
local output = root .. "/background"
vim.fn.mkdir(theme, "p")
vim.fn.writefile({ "dark" }, theme .. "current")
local queries = 0
local color = "ffff/ffff/ffff"
local job = vim.fn.jobstart({ vim.v.progpath, "-i", "NONE", "-u", "tests/appearance.lua" }, {
    pty = true,
    env = { XDG_CONFIG_HOME = root, NVIM_APPEARANCE_TEST = output, TERM = "xterm-256color" },
    on_stdout = function(id, data)
        if color and table.concat(data, "\n"):find("\027]11;?", 1, true) then
            queries = queries + 1
            vim.fn.chansend(id, "\027]11;rgb:" .. color .. "\007")
        end
    end,
})

local function expect(mode)
    assert(
        vim.wait(2000, function()
            return vim.fn.filereadable(output) == 1 and vim.fn.readfile(output)[1] == mode
        end),
        "expected " .. mode
    )
end

local ok, err = pcall(function()
    expect("light")
    vim.wait(250)
    local initial = queries
    vim.fn.chansend(job, "\027[O\027[I")
    vim.wait(3300)
    assert(queries == initial, "unexpected focus or periodic background query")
    expect("light")

    -- Simulate native mode 2031 notifications, then a UI detach.
    color = "19/1a/1c"
    vim.fn.chansend(job, "\027[?997;1n")
    expect("dark")
    color = "ff/ff/ff"
    vim.fn.chansend(job, "\027[?997;2n")
    expect("light")
    color = nil
    vim.fn.chansend(job, ":doautocmd UILeave\r")
    expect("dark")
end)
color = nil
vim.fn.jobstop(job)
vim.fn.jobwait({ job }, 1000)
vim.fn.delete(root, "rf")
assert(ok, err)
