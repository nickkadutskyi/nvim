--- MODULE DEFINITION ----------------------------------------------------------

--- Shows the current Markdown file in a split of the terminal, next to Neovim.
--- The page comes from `markdown-preview` in nixos-config, which draws it with
--- Ladybird and updates it on save.
---@class ide.MarkdownPreview
local M = {}
local I = {}

---@type ide.Opts.MarkdownPreview
I.opts = nil

---@param opts ide.Opts.MarkdownPreview
function M.setup(opts)
    I.opts = opts

    local desc = "Markdown: preview the current file in a split to the right"
    if opts.command then
        vim.api.nvim_create_user_command(opts.command, M.open, { desc = desc })
    end
    if opts.key then
        vim.keymap.set("n", opts.key, M.open, { desc = desc })
    end
end

--- Opens a preview of the current buffer's file
function M.open()
    local buf = vim.api.nvim_get_current_buf()
    local path = vim.api.nvim_buf_get_name(buf)
    -- Symlinks count as the file they point to, like in markdown-preview
    local extension = vim.fn.fnamemodify(vim.fn.resolve(path), ":e"):lower()
    if vim.bo[buf].buftype ~= "" or not vim.list_contains(I.opts.extensions, extension) then
        return I.fail("Not a Markdown file")
    end
    if vim.fn.filereadable(path) == 0 then
        return I.fail("Save the file first, the preview reads it from disk")
    end

    local program = vim.fn.exepath(I.opts.program)
    if program == "" then
        return I.fail(I.opts.program .. " is not installed")
    end

    local split = I.get_split()
    if not split then
        return I.fail("Only works in Rex, or in Ghostty on macOS")
    end

    -- Starts like Neovim, then follows the terminal between light and dark
    local args = { program, "--start-appearance", vim.o.background, "--title=" .. I.get_title(path) }
    local socket, server
    if I.opts.sync_scroll then
        socket, server = I.share_position(buf)
    end
    if socket then
        table.insert(args, "--follow=" .. socket)
    end
    table.insert(args, path)

    vim.system(split(args), { text = true }, function(result)
        if result.code == 0 then
            return
        end
        vim.schedule(function()
            if server and not server:is_closing() then
                server:close()
            end
            I.fail(vim.trim(result.stderr))
        end)
    end)
end

--- INTERNAL DATA --------------------------------------------------------------

-- Runs a command in a split to the right and keeps the focus in Neovim
I.ghostty_split = [[
on run argv
    tell application "Ghostty"
        set editor to focused terminal of selected tab of front window
        set preview to new surface configuration
        set initial input of preview to item 1 of argv & linefeed
        split editor direction right with configuration preview
        focus editor
    end tell
end run
]]

--- INTERNAL FUNCTIONS ---------------------------------------------------------

---@param message string
function I.fail(message)
    vim.notify(message, vim.log.levels.ERROR, { title = "Markdown Preview" })
end

--- Finds how to open a split in the terminal Neovim runs in
---@return (fun(args: string[]): string[])? # makes the command that runs `args` in a split
function I.get_split()
    if vim.env.REX_BLOCK then
        return function(args)
            return vim.list_extend({ "rex", "split", "--block", vim.env.REX_BLOCK, "--focus=false", "--" }, args)
        end
    end
    if vim.env.TERM_PROGRAM == "ghostty" and vim.fn.has("mac") == 1 then
        return function(args)
            -- Typed into the new shell, because Ghostty keeps the split open after a
            -- `command` exits. The leading space keeps it out of the shell history.
            local command = " exec " .. table.concat(vim.tbl_map(vim.fn.shellescape, args), " ")
            return { "osascript", "-e", I.ghostty_split, command }
        end
    end
end

--- Names the pane after the file, relative to the directory Neovim was started
--- in. Stays absolute if the file is elsewhere or was opened that way.
---@param path string
---@return string
function I.get_title(path)
    local relative = not vim.list_contains(vim.v.argv, path) and vim.fs.relpath(vim.g.ide_start_dir, path)
    return relative or path
end

--- Tells a preview where the cursor is in the buffer and in its window, so the
--- preview scrolls with both. All of it ends when the preview closes, because
--- that closes the connection.
---@param buf integer
---@return string? socket the preview connects to
---@return uv.uv_pipe_t? server
function I.share_position(buf)
    local socket = vim.fn.tempname()
    local server = assert(vim.uv.new_pipe())
    if not server:bind(socket) then
        server:close()
        return
    end

    server:listen(1, function()
        local preview = assert(vim.uv.new_pipe())
        server:accept(preview)
        server:close()
        vim.schedule(function()
            I.send_positions(buf, preview, "ide.markdown-preview:" .. socket)
        end)
    end)
    return socket, server
end

---@param buf integer
---@param preview uv.uv_pipe_t
---@param name string augroup name, one for each preview
function I.send_positions(buf, preview, name)
    local group = vim.api.nvim_create_augroup(name, {})
    local last
    local function send(win)
        if not vim.api.nvim_win_is_valid(win) or vim.api.nvim_win_get_buf(win) ~= buf then
            return
        end
        local position = vim.json.encode(I.get_position(win))
        if position ~= last then
            last = position
            preview:write(position .. "\n")
        end
    end
    local function stop()
        pcall(vim.api.nvim_del_augroup_by_id, group)
        if not preview:is_closing() then
            preview:close()
        end
    end

    preview:read_start(function(_, data)
        if not data then
            vim.schedule(stop)
        end
    end)
    vim.api.nvim_create_autocmd("WinScrolled", {
        group = group,
        callback = function()
            for win in pairs(vim.v.event) do
                if win ~= "all" then
                    send(tonumber(win))
                end
            end
        end,
    })
    vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
        group = group,
        buffer = buf,
        callback = function()
            send(vim.api.nvim_get_current_win())
        end,
    })
    vim.api.nvim_create_autocmd("BufWipeout", { group = group, buffer = buf, callback = stop })
    send(vim.fn.bufwinid(buf))
end

--- The preview shows the cursor's line as far down as the window does. Counts the
--- rows of a wrapped line, but not the columns, so the preview stays still when
--- the cursor moves sideways.
---@param win integer
---@return {line: number, at: number, total: integer} # `at` goes from 0 (top of the window) to 1 (bottom)
function I.get_position(win)
    local lnum = vim.api.nvim_win_get_cursor(win)[1]
    local row, column = unpack(vim.api.nvim_win_call(win, function()
        return { vim.fn.winline(), vim.fn.virtcol(".") }
    end))
    local range = { start_row = lnum - 1, end_row = lnum - 1, start_vcol = 0 }
    local rows = math.max(vim.api.nvim_win_text_height(win, range).all, 1)
    range.end_vcol = math.max(column, 1)
    local above = math.min(vim.api.nvim_win_text_height(win, range).all, rows) - 1
    local at = (row - 1) / math.max(vim.api.nvim_win_get_height(win) - 1, 1)
    return {
        line = lnum + math.min((math.max(above, 0) + at) / rows, 0.999),
        at = at,
        total = vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(win)),
    }
end

return M
