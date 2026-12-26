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
    local cmd
    if vim.env.REX_BLOCK then
        cmd = {
            "rex",
            "split",
            "--block",
            vim.env.REX_BLOCK,
            "--focus=false",
            "--",
            preview,
            "--start-appearance",
            vim.o.background,
            title,
            path,
        }
    elseif vim.env.TERM_PROGRAM == "ghostty" and vim.fn.has("mac") == 1 then
        -- Typed into the new shell, because Ghostty keeps the split open after a
        -- `command` exits. The leading space keeps it out of the shell history.
        local command = (" exec %s --start-appearance %s %s %s"):format(
            vim.fn.shellescape(preview),
            vim.o.background,
            vim.fn.shellescape(title),
            vim.fn.shellescape(path)
        )
        cmd = { "osascript", "-e", ghostty_split, command }
    else
        return fail("Only works in Rex, or in Ghostty on macOS")
    end

    vim.system(cmd, { text = true }, function(result)
        if result.code ~= 0 then
            vim.schedule(function()
                fail(vim.trim(result.stderr))
            end)
        end
    end)
end, { desc = "Markdown: preview the current file in a split to the right" })
