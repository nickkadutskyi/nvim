local utils = require("ide.utils")
local spec = require("ide.spec.builder")

--- AUTOCMDS -------------------------------------------------------------------
utils.run.now_if_arg_or_deferred(function()
    utils.autocmd.create({ "BufWritePre" }, {
        group = "settings.auto-create-dir",
        desc = "Auto create directory when saving a file",
        callback = function(event)
            if event.match:match("^%w%w+:[\\/][\\/]") then
                return
            end
            local file = vim.uv.fs_realpath(event.match) or event.match
            vim.fn.mkdir(vim.fn.fnamemodify(file, ":p:h"), "p")
        end,
    })
    utils.autocmd.create({ "FocusGained", "TermClose", "TermLeave" }, {
        group = "settings.checktime",
        desc = "Check if we need to reload the file when it changed",
        callback = function()
            if vim.o.buftype ~= "nofile" then
                vim.cmd("checktime")
            end
        end,
    })
    utils.autocmd.create("TextYankPost", {
        group = "settings.highlight-yank",
        desc = "Highlight yanked text",
        callback = function()
            (vim.hl.hl_op or vim.hl.on_yank)()
        end,
    })
    utils.run.on_deferred(function()
        -- Starts LSP logs rotation
        require("ide.lsp").rotate_lsp_logs()
        vim.fn.timer_start(3600000, require("ide.lsp").rotate_lsp_logs, { ["repeat"] = -1 })
    end)
end)

--- PLUGINS --------------------------------------------------------------------

spec.add({
    -- "folke/snacks.nvim",
    "snacks.nvim",
    ---@type snacks.Config
    opts = {
        ---@class snacks.bigfile.Config
        bigfile = { enabled = true },
        -- Moves git status to the right side of the row numbers like in IntelliJ
        statuscolumn = {
            enabled = true,
            folds = {
                open = true, -- show open fold icons
                git_hl = true, -- use Git Signs hl for fold icons
            },
        },
        image = {
            enabled = true,
            formats = {
                "png",
                "jpg",
                "jpeg",
                "gif",
                "bmp",
                "webp",
                "tiff",
                "heic",
                "avif",
                "mp4",
                "mov",
                "avi",
                "mkv",
                "webm",
                "pdf",
                "svg",
            },
        },
    },
})
