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

vim.api.nvim_create_user_command("MarkdownPreview", function()
    local function fail(message)
        vim.notify(message, vim.log.levels.ERROR, { title = "MarkdownPreview" })
    end

    local path = vim.api.nvim_buf_get_name(0)
    if vim.fn.filereadable(path) == 0 then
        return fail("Save the file first, leaf reads it from disk")
    end

    local leaf = vim.fn.exepath("leaf")
    if leaf == "" then
        return fail("leaf is not installed")
    end

    -- leaf reads its theme only when it starts
    local theme = "jb-" .. vim.o.background
    local cmd
    if vim.env.REX_BLOCK then
        cmd = {
            "rex",
            "split",
            "--block",
            vim.env.REX_BLOCK,
            "--focus=false",
            "--",
            leaf,
            "--theme",
            theme,
            "--watch",
            path,
        }
    elseif vim.env.TERM_PROGRAM == "ghostty" and vim.fn.has("mac") == 1 then
        -- Typed into the new shell, because Ghostty keeps the split open after a
        -- `command` exits. The leading space keeps it out of the shell history.
        local command = (" exec %s --theme %s --watch %s"):format(
            vim.fn.shellescape(leaf),
            theme,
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
end, { desc = "Markdown: preview the current file with leaf in a split to the right" })
