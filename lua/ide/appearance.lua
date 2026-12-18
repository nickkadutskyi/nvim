-- Neovim handles OSC 11 colors and mode 2031 theme notifications itself.
-- Use the host theme only if the terminal is unavailable.
local M = {}

function M.setup()
    local config = vim.env.XDG_CONFIG_HOME or vim.fn.expand("~/.config")
    local current = vim.fs.joinpath(config, "tool-theme", "current")
    local answered = false
    local group = vim.api.nvim_create_augroup("IDEAppearance", { clear = true })

    -- Setting background directly from an init script can disable native
    -- detection. Apply the fallback after startup and recheck for replies.
    local fallback = vim.schedule_wrap(function()
        if answered then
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
                answered = true
            end
        end,
    })

    local function query()
        if #vim.api.nvim_list_uis() > 0 then
            vim.api.nvim_ui_send("\027]11;?\007")
        end
    end

    vim.api.nvim_create_autocmd({ "UIEnter", "VimResume" }, {
        group = group,
        callback = vim.schedule_wrap(query),
    })
    vim.api.nvim_create_autocmd("UILeave", {
        group = group,
        callback = function()
            answered = false
            fallback()
            vim.schedule(query)
        end,
    })

    -- Give the initial OSC 11 response time to arrive. Subsequent changes
    -- come from the terminal's own notifications.
    vim.schedule(query)
    vim.defer_fn(fallback, 1000)
end

return M
