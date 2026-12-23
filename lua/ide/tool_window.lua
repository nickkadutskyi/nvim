--- MODULE DEFINITION ----------------------------------------------------------

---@class ide.ToolWindow
local M = {}

---@param position? "left"|"right"
---@param close_on_leave? boolean
---@param callaback_on_leave? function(e: table, winid: integer, winnr: integer, bufnr: integer)
---@param callaback_on_close? function(e: table, winid: integer, winnr: integer, bufnr: integer)
---@param bufnr? number
function M.create(
    title,
    position,
    close_on_leave,
    callback_before_entering,
    callaback_on_leave,
    callaback_on_close,
    bufnr
)
    position = position or "left"
    if close_on_leave == nil then
        close_on_leave = true
    end
    -- close_on_leave = close_on_leave ~= nil and close_on_leave or true
    local width = 45
    local col, border
    if position == "left" then
        col = 0
        border = require("jb.borders").borders.tool_window.left
    elseif position == "right" then
        col = vim.o.columns - width
        border = require("jb.borders").borders.tool_window.right
    else
        error("Position must be either 'left' or 'right'")
    end
    local opts = {
        relative = "editor",
        width = width,
        height = vim.o.lines - (vim.o.cmdheight + 3),
        row = 0,
        col = col,
        zindex = 100,
        style = "minimal",
        border = border,
        title = title,
        title_pos = "left",
        -- Provides empty full-width footer to use its underline as border
        footer = string.rep(" ", width),
    }
    bufnr = (bufnr and vim.api.nvim_buf_is_valid(bufnr)) and bufnr or vim.api.nvim_create_buf(false, true)
    local winid = vim.api.nvim_open_win(bufnr, false, opts)
    local winnr = vim.api.nvim_win_get_number(winid)
    local bufnrs = { [bufnr] = true }
    vim.api.nvim_set_option_value(
        "winhl",
        "FloatTitle:ToolWindowFloatTitle,"
            .. "FloatFooter:ToolWindowFloatFooter,"
            .. "NormalFloat:ToolWindowFloatNormal",
        { win = winid }
    )
    local close_tool_window = function()
        -- Requires delay to ensure the window is left
        vim.schedule(function()
            if vim.api.nvim_win_is_valid(winid) then
                vim.api.nvim_win_close(winid, true)
            end
        end)
    end
    local leave_tool_window = function(e)
        if type(callaback_on_leave) == "function" then
            callaback_on_leave(e, winid, winnr, bufnr)
        end
        if close_on_leave then
            close_tool_window()
        end
    end
    local group = vim.api.nvim_create_augroup("ide.tool-window-" .. winid, { clear = true })
    vim.api.nvim_create_autocmd({ "WinLeave" }, {
        group = group,
        nested = true,
        callback = function(e)
            local ebuf_curr_winid = vim.fn.bufwinid(e.buf)
            if ebuf_curr_winid == winid then
                leave_tool_window(e)
            end
        end,
    })
    vim.api.nvim_create_autocmd("VimResized", {
        group = group,
        callback = function(e)
            vim.api.nvim_win_set_height(winid, vim.o.lines - (vim.o.cmdheight + 3))
        end,
    })
    vim.api.nvim_create_autocmd("WinClosed", {
        pattern = tostring(winid),
        group = group,
        callback = function(e)
            bufnrs[e.buf] = true
            vim.api.nvim_del_augroup_by_id(group)
            for nr, _ in pairs(bufnrs) do
                vim.api.nvim_buf_delete(nr, { force = true })
            end
            if type(callaback_on_close) == "function" then
                callaback_on_close(e, winid, winnr, bufnr)
            end
        end,
    })
    vim.api.nvim_create_autocmd({ "WinEnter", "TermEnter" }, {
        group = group,
        nested = true,
        callback = function(e)
            local ebuf_curr_winid = vim.fn.bufwinid(e.buf)
            if ebuf_curr_winid == winid then
                bufnrs[e.buf] = true
                for _, lhs in ipairs({ "<Esc>", "q", "<A-Esc>" }) do
                    vim.keymap.set("n", lhs, function()
                        if close_on_leave or lhs == "q" then
                            vim.api.nvim_win_close(winid, true)
                        end
                    end, { buffer = e.buf })
                end
            else
                -- Entering Terminal mode doesn't trigger WinLeave in previous window
                -- So it is tracked here to indicate WinLeave
                if e.event == "TermEnter" then
                    leave_tool_window(e)
                end
            end
        end,
    })
    if type(callback_before_entering) == "function" then
        callback_before_entering(winid, winnr, bufnr)
    end

    vim.schedule(function()
        vim.fn.win_gotoid(winid)
    end)

    return bufnr, winid, winnr
end

return M
