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

    local actions = {
        edit_preview = { M.edit_preview, "Markdown: [m]arkdown [e]ditor and preview side by side" },
        preview = { M.preview, "Markdown: [m]arkdown [p]review in full screen" },
        close = { M.close, "Markdown: [m]arkdown preview [c]lose" },
    }
    for name, action in pairs(opts.actions) do
        local run, desc = unpack(actions[name])
        if action.command then
            vim.api.nvim_create_user_command(action.command, run, { desc = desc })
        end
        if action.key then
            vim.keymap.set("n", action.key, run, { desc = desc })
        end
    end

    vim.api.nvim_create_autocmd("VimLeavePre", {
        group = vim.api.nvim_create_augroup("ide.markdown-preview", {}),
        desc = "Markdown: close the previews with Neovim",
        callback = I.close_all,
    })
end

--- Shows the preview of the current file next to Neovim, which keeps the focus
function M.edit_preview()
    I.open(false)
end

--- Shows the preview of the current file over the whole tab and focuses it
function M.preview()
    I.open(true)
end

--- Closes the preview of the current file
function M.close()
    local buf = vim.api.nvim_get_current_buf()
    local preview = I.previews[buf]
    if not preview then
        return I.fail("No preview is open for this file")
    end
    I.disconnect(buf, preview)
    -- Without a pane it is still opening, and closes as soon as it is there
    preview.closed = true
    if preview.pane then
        I.run(preview.terminal.close(preview.pane))
    end
end

--- INTERNAL DATA --------------------------------------------------------------

---@class ide.MarkdownPreview.Preview
---@field terminal ide.MarkdownPreview.Terminal
---@field full boolean whether to show it over the whole tab once it is open
---@field closed? boolean
---@field pane? string ID of its pane, once it is open
---@field server? uv.uv_pipe_t waits for the preview to connect
---@field pipe? uv.uv_pipe_t open for as long as the preview is
---@field group? integer autocmds that send the position

--- Open previews by buffer
---@type table<integer, ide.MarkdownPreview.Preview>
I.previews = {}

--- `open`, `show` and `close` make commands
---@class ide.MarkdownPreview.Terminal
---@field open fun(args: string[]): string[] runs `args` in a split to the right and keeps the focus in Neovim
---@field get_pane fun(output: string): string gets the ID of the new pane from what `open` printed
---@field show fun(pane: string): string[] focuses the pane and makes it fill the tab
---@field close fun(pane: string): string[]

---@type ide.MarkdownPreview.Terminal
I.rex = {
    -- The ID of Neovim's pane also stands for the session it is in
    open = function(args)
        local block = vim.env.REX_BLOCK
        return vim.list_extend({ "rex", "split", "-s", block, "-b", block, "--focus=false", "--json", "--" }, args)
    end,
    get_pane = function(output)
        -- Not `anchor_id`, that is the pane Neovim is in
        return vim.json.decode(output).block_ids[1]
    end,
    show = function(pane)
        local script = 'rex zoom -s "$1" "$2" --on && rex focus -s "$1" "$2"'
        return { "sh", "-c", script, "sh", vim.env.REX_BLOCK, pane }
    end,
    close = function(pane)
        -- Finds the session by the preview, because Neovim's pane may be gone
        return { "rex", "block", "close", "-s", pane, pane }
    end,
}

---@type ide.MarkdownPreview.Terminal
I.ghostty = {
    open = function(args)
        -- Typed into the new shell, because Ghostty keeps the split open after a
        -- `command` exits. The leading space keeps it out of the shell history.
        local command = " exec " .. table.concat(vim.tbl_map(vim.fn.shellescape, args), " ")
        local script = [[
on run argv
    tell application "Ghostty"
        set editor to focused terminal of selected tab of front window
        set settings to new surface configuration
        set initial input of settings to item 1 of argv & linefeed
        set preview to split editor direction right with configuration settings
        focus editor
        return id of preview
    end tell
end run
]]
        return { "osascript", "-e", script, command }
    end,
    get_pane = vim.trim,
    show = function(pane)
        local script = [[
on run argv
    tell application "Ghostty"
        set preview to first terminal whose id is item 1 of argv
        focus preview
        perform action "toggle_split_zoom" on preview
    end tell
end run
]]
        return { "osascript", "-e", script, pane }
    end,
    close = function(pane)
        local script = [[
on run argv
    tell application "Ghostty" to close (first terminal whose id is item 1 of argv)
end run
]]
        return { "osascript", "-e", script, pane }
    end,
}

--- INTERNAL FUNCTIONS ---------------------------------------------------------

---@param message string
function I.fail(message)
    vim.notify(message, vim.log.levels.ERROR, { title = "Markdown Preview" })
end

--- Runs a command and shows its error if it fails
---@param cmd string[]
---@param done? fun(output: string?) gets no output if the command failed
function I.run(cmd, done)
    vim.system(cmd, { text = true }, function(result)
        vim.schedule(function()
            if result.code ~= 0 then
                I.fail(vim.trim(result.stderr))
            end
            if done then
                done(result.code == 0 and result.stdout or nil)
            end
        end)
    end)
end

--- The terminal Neovim runs in, if it can show previews
---@return ide.MarkdownPreview.Terminal?
function I.get_terminal()
    if vim.env.REX_BLOCK then
        return I.rex
    end
    if vim.env.TERM_PROGRAM == "ghostty" and vim.fn.has("mac") == 1 then
        return I.ghostty
    end
end

--- Opens a preview of the current file, or uses the one that is already open
---@param full boolean whether to show it over the whole tab
function I.open(full)
    local buf = vim.api.nvim_get_current_buf()
    local current = I.previews[buf]
    if current then
        current.full = full
        if full and current.pane then
            I.run(current.terminal.show(current.pane))
        end
        return
    end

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

    local terminal = I.get_terminal()
    if not terminal then
        return I.fail("Only works in Rex, or in Ghostty on macOS")
    end

    ---@type ide.MarkdownPreview.Preview
    local preview = { terminal = terminal, full = full }
    local socket = I.listen(buf, preview)
    if not socket then
        return I.fail("Could not create a socket for the preview")
    end
    I.previews[buf] = preview

    -- Starts like Neovim, then follows the terminal between light and dark
    local args = { program, "--start-appearance", vim.o.background, "--title=" .. I.get_title(path) }
    vim.list_extend(args, { "--follow=" .. socket, path })
    I.run(terminal.open(args), function(output)
        preview.pane = output and terminal.get_pane(output)
        if not preview.pane then
            return I.disconnect(buf, preview)
        end
        if preview.closed then
            return I.run(terminal.close(preview.pane))
        end
        if preview.full then
            I.run(terminal.show(preview.pane))
        end
    end)
end

--- Closes all previews while Neovim exits
function I.close_all()
    for _, preview in pairs(I.previews) do
        -- One that is still opening has no pane yet
        vim.wait(1000, function()
            return preview.pane ~= nil
        end, 20)
        if preview.pane then
            -- Neovim doesn't wait for it, so quitting stays fast
            vim.system(preview.terminal.close(preview.pane), { detach = true, stdout = false, stderr = false })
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

--- Makes a socket for the preview. The connection shows whether the preview is
--- still open, and carries the position to scroll to.
---@param buf integer
---@param preview ide.MarkdownPreview.Preview
---@return string? socket
function I.listen(buf, preview)
    local socket = vim.fn.tempname()
    local server = assert(vim.uv.new_pipe())
    if not server:bind(socket) then
        server:close()
        return
    end

    preview.server = server
    server:listen(1, function()
        local pipe = assert(vim.uv.new_pipe())
        server:accept(pipe)
        server:close()
        preview.pipe = pipe
        pipe:read_start(function(_, data)
            if not data then
                vim.schedule(function()
                    I.disconnect(buf, preview)
                end)
            end
        end)
        vim.schedule(function()
            if I.opts.sync_scroll and not pipe:is_closing() then
                I.send_positions(buf, preview)
            end
        end)
    end)
    return socket
end

--- Forgets a preview and removes its socket
---@param buf integer
---@param preview ide.MarkdownPreview.Preview
function I.disconnect(buf, preview)
    if I.previews[buf] == preview then
        I.previews[buf] = nil
    end
    if preview.group then
        vim.api.nvim_del_augroup_by_id(preview.group)
        preview.group = nil
    end
    for _, handle in pairs({ preview.server, preview.pipe }) do
        if not handle:is_closing() then
            handle:close()
        end
    end
end

--- Tells the preview where the cursor is in the buffer and in its window, so the
--- preview scrolls with both
---@param buf integer
---@param preview ide.MarkdownPreview.Preview
function I.send_positions(buf, preview)
    local group = vim.api.nvim_create_augroup("ide.markdown-preview-" .. buf, {})
    preview.group = group
    local last
    local function send(win)
        if not vim.api.nvim_win_is_valid(win) or vim.api.nvim_win_get_buf(win) ~= buf then
            return
        end
        local position = vim.json.encode(I.get_position(win))
        if position ~= last then
            last = position
            preview.pipe:write(position .. "\n")
        end
    end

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
    vim.api.nvim_create_autocmd("BufWipeout", {
        group = group,
        buffer = buf,
        callback = function()
            I.disconnect(buf, preview)
        end,
    })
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
