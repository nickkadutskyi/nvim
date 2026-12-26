local spec = require("ide.spec.builder")

spec.add({ "nvim-treesitter", opts = { ensure_installed = { "markdown", "markdown_inline" } } })

-- Runs a command in a split to the right and keeps the focus in Neovim
local ghostty_split = [[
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

-- Tells a preview where the cursor is in the buffer and in its window, so the
-- preview scrolls with both.
-- Returns the socket the preview connects to. All of it ends when the preview
-- closes, because that closes the connection.
local function share_scroll(buf)
    local socket = vim.fn.tempname()
    local server = assert(vim.uv.new_pipe())
    if not server:bind(socket) then
        return server:close()
    end

    server:listen(1, function()
        local preview = assert(vim.uv.new_pipe())
        server:accept(preview)
        server:close()

        vim.schedule(function()
            local group = vim.api.nvim_create_augroup("MarkdownPreview:" .. socket, {})
            local function stop()
                pcall(vim.api.nvim_del_augroup_by_id, group)
                if not preview:is_closing() then
                    preview:close()
                end
            end
            local last
            local function send(win)
                if not vim.api.nvim_win_is_valid(win) or vim.api.nvim_win_get_buf(win) ~= buf then
                    return
                end
                -- The preview shows the cursor's line as far down as the window does.
                -- Counts the rows of a wrapped line, but not the columns, so the
                -- preview stays still when the cursor moves sideways.
                local lnum = vim.api.nvim_win_get_cursor(win)[1]
                local range = { start_row = lnum - 1, end_row = lnum - 1, start_vcol = 0 }
                local rows = math.max(vim.api.nvim_win_text_height(win, range).all, 1)
                local row, column = unpack(vim.api.nvim_win_call(win, function()
                    return { vim.fn.winline(), vim.fn.virtcol(".") }
                end))
                range.end_vcol = math.max(column, 1)
                local above = math.min(vim.api.nvim_win_text_height(win, range).all, rows) - 1
                local at = (row - 1) / math.max(vim.api.nvim_win_get_height(win) - 1, 1)
                local position = vim.json.encode({
                    line = lnum + math.min((math.max(above, 0) + at) / rows, 0.999),
                    at = at,
                    total = vim.api.nvim_buf_line_count(buf),
                })
                if position ~= last then
                    last = position
                    preview:write(position .. "\n")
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
        end)
    end)
    return socket, server
end

-- The extensions markdown-preview accepts
local extensions = { "md", "markdown", "mdown", "mkd", "mkdn", "mdx" }

vim.api.nvim_create_user_command("MarkdownPreview", function()
    local function fail(message)
        vim.notify(message, vim.log.levels.ERROR, { title = "MarkdownPreview" })
    end

    local path = vim.api.nvim_buf_get_name(0)
    -- Symlinks count as the file they point to, like in markdown-preview
    local extension = vim.fn.fnamemodify(vim.fn.resolve(path), ":e"):lower()
    if vim.bo.buftype ~= "" or not vim.list_contains(extensions, extension) then
        return fail("Not a Markdown file")
    end
    if vim.fn.filereadable(path) == 0 then
        return fail("Save the file first, the preview reads it from disk")
    end

    -- From nixos-config. Shows the file with Ladybird and updates it on save.
    local preview = vim.fn.exepath("markdown-preview")
    if preview == "" then
        return fail("markdown-preview is not installed")
    end

    -- Names the pane after the file, relative to the directory Neovim was started
    -- in. Stays absolute if the file is elsewhere or was opened that way.
    local relative = not vim.list_contains(vim.v.argv, path) and vim.fs.relpath(vim.g.ide_start_dir, path)
    local title = "--title=" .. (relative or path)

    -- Starts like Neovim, then follows the terminal between light and dark
    local socket, server = share_scroll(vim.api.nvim_get_current_buf())
    local args = { preview, "--start-appearance", vim.o.background, title }
    if socket then
        args[#args + 1] = "--follow=" .. socket
    end
    args[#args + 1] = path

    local cmd
    if vim.env.REX_BLOCK then
        cmd = vim.list_extend({ "rex", "split", "--block", vim.env.REX_BLOCK, "--focus=false", "--" }, args)
    elseif vim.env.TERM_PROGRAM == "ghostty" and vim.fn.has("mac") == 1 then
        -- Typed into the new shell, because Ghostty keeps the split open after a
        -- `command` exits. The leading space keeps it out of the shell history.
        local command = " exec " .. table.concat(vim.tbl_map(vim.fn.shellescape, args), " ")
        cmd = { "osascript", "-e", ghostty_split, command }
    else
        if server then
            server:close()
        end
        return fail("Only works in Rex, or in Ghostty on macOS")
    end

    vim.system(cmd, { text = true }, function(result)
        if result.code ~= 0 then
            vim.schedule(function()
                if server and not server:is_closing() then
                    server:close()
                end
                fail(vim.trim(result.stderr))
            end)
        end
    end)
end, { desc = "Markdown: preview the current file in a split to the right" })
