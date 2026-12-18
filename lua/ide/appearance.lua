-- Neovim handles OSC 11 colors and mode 2031 theme notifications itself.
-- Rex may change clients without detaching the TUI or sending a theme change.
local M = {}

function M.setup(interval)
    interval = interval or 3000
    local config = vim.env.XDG_CONFIG_HOME or vim.fn.expand("~/.config")
    local current = vim.fs.joinpath(config, "tool-theme", "current")
    local last_reply
    local group = vim.api.nvim_create_augroup("IDEAppearance", { clear = true })

    -- Setting background directly from an init script can disable native
    -- detection. Apply the fallback after startup and recheck for replies.
    local fallback = vim.schedule_wrap(function()
        if last_reply then
            return
        end
        -- Read the host setting only while the terminal is silent. Leave
        -- Neovim's own choice intact on machines without this Nix config.
        local file = io.open(current, "r")
        if file then
            local host = file:read("*l")
            file:close()
            if (host == "dark" or host == "light") and vim.o.background ~= host then
                vim.o.background = host
            end
        end
    end)

    vim.api.nvim_create_autocmd("TermResponse", {
        group = group,
        callback = function(event)
            if event.data.sequence:match("^\027%]11;rgba?:") then
                last_reply = vim.uv.now()
            end
        end,
    })

    local function query()
        if #vim.api.nvim_list_uis() > 0 then
            vim.api.nvim_ui_send("\027]11;?\007")
        end
    end

    vim.api.nvim_create_autocmd({ "UIEnter", "FocusGained", "VimResume" }, {
        group = group,
        callback = vim.schedule_wrap(query),
    })
    vim.api.nvim_create_autocmd("UILeave", {
        group = group,
        callback = function()
            last_reply = nil
            fallback()
            vim.schedule(query)
        end,
    })

    -- Allow a missed reply before falling back on a quiet connection.
    vim.fn.timer_start(interval, function()
        if not last_reply or vim.uv.now() - last_reply >= 2 * interval then
            last_reply = nil
            fallback()
        end
        query()
    end, { ["repeat"] = -1 })
    vim.schedule(query)
end

return M
