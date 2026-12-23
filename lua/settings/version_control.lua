local spec = require("ide.spec.builder")
local utils = require("ide.utils")

--- OPTIONS --------------------------------------------------------------------

-- Highlight changed fragments as whole words, like IntelliJ, not single chars.
vim.opt.diffopt:remove("inline:char")
vim.opt.diffopt:append("inline:word")

--- AUTOCMDS -------------------------------------------------------------------

utils.run.now_if_arg_or_deferred(function()
    utils.autocmd.create({ "BufEnter", "BufWritePost" }, {
        group = "settings.update-git-status-hl",
        callback = function(e)
            -- TODO: Move this from kdtsk to ide
            Utils.set_git_status_hl(e.buf)
        end,
    })
end)

--- PLUGINS --------------------------------------------------------------------

spec.add({
    "nvim-treesitter",
    ---@type ide.Opts.Treesitter
    opts = {
        ensure_installed = {
            "jjdescription",
            "gitignore",
            "gitcommit",
            "git_config",
            "git_rebase",
            "diff",
        },
    },
})
spec.add({
    "nvim-lint",
    ---@param opts ide.Opts.Lint
    opts = function(_, opts)
        local gitlint = require("lint").linters.gitlint

        gitlint.args = gitlint.args or {}

        vim.list_extend(gitlint.args, {
            -- "--staged",
            "--contrib",
            "CT1",
            "-c",
            "CT1.types=fix,feat,chore,docs,style,refactor,perf,test,revert,ci,build,wip",
            "--ignore",
            "T5,B6",
        })

        return vim.tbl_deep_extend("force", opts, {
            linters_by_ft = {
                gitcommit = { { "gitlint", nil, nil, true } },
            },
        })
    end,
})

spec.add({
    "dlyongemallo/diffview-plus.nvim",
    -- jj starts Neovim with the last two as its merge tool and diff editor.
    cmd = {
        "DiffviewOpen",
        "DiffviewFileHistory",
        "DiffviewDiffFiles",
        "DiffviewDiffDirs",
        "DiffviewMergeFiles",
    },
    opts = {
        enhanced_diff_hl = true,
        show_help_hints = false,
        icons = { -- Only applies when use_icons is true.
            folder_closed = "",
            folder_open = "",
        },
        view = {
            -- IntelliJ-style ribbons joining changed blocks across the panes.
            connector_ribbons = { enabled = true, style = "auto" },
            -- Fold unchanged code in the unified layout too, like diff mode does
            -- in the split one.
            inline = { fold_unchanged = true },
        },
        keymaps = (function()
            -- Replaces `cycle_layout`: pin split or unified, and toggle back
            -- onto the layout the width picks to return to auto.
            local toggle = {
                "n",
                "g<C-x>",
                function()
                    require("ide.diffview_layout").toggle()
                end,
                { desc = "Toggle split and unified diff (back to auto by width)" },
            }
            return { view = { toggle }, file_panel = { toggle }, file_history_panel = { toggle } }
        end)(),
    },
})

spec.add({
    -- TODO change position of hunk float so it appears under the row and to the left
    -- TODO find out if I can use regular colors for hunk preview
    -- TODO style this plugin in jb.nvim color scheme
    -- Visibility for changes compared to current git branch in the gutter
    "lewis6991/gitsigns.nvim",
    opts = {
        signs = {
            add = { text = "▐ " },
            change = { text = "▐ " },
            delete = { text = "▁" },
            topdelete = { text = "▔" },
            changedelete = { text = "▐" },
            untracked = { text = "▐" },
        },
        signs_staged = {
            add = { text = "║" },
            change = { text = "║" },
            delete = { text = "‗" },
            topdelete = { text = "═" },
            changedelete = { text = "≈" },
            untracked = { text = "┆" },
        },
        culhl = true,
        diff_opts = {
            internal = true,
        },
        attach_to_untracked = true,
        current_line_blame = true, -- Toggle with `:Gitsigns toggle_current_line_blame`

        current_line_blame_opts = {
            virt_text = true,
            virt_text_pos = "eol", -- 'eol' | 'overlay' | 'right_align'
            delay = 400,
            ignore_whitespace = false,
            virt_text_priority = 100,
            use_focus = true,
        },
        current_line_blame_formatter = "<author>, <author_time:%m/%d/%y>, <author_time:%I:%M %p> · <summary>",
        preview_config = {
            -- Options passed to nvim_open_win
            border = "single",
            style = "minimal",
            relative = "cursor",
            row = 0,
            col = 1,
        },
        -- TODO: Move this keymaps into keymaps
        on_attach = function(bufnr)
            local gitsigns = require("gitsigns")

            -- Hunk Actions
            -- Previewing changes
            vim.keymap.set("n", "<localleader>hp", gitsigns.preview_hunk, {
                buffer = bufnr,
                desc = "VCS: [h]unk [p]review",
            })
            vim.keymap.set("n", "<localleader>hP", gitsigns.preview_hunk_inline, {
                buffer = bufnr,
                desc = "VCS: [h]unk [P]review inline",
            })
            -- Staging changes
            vim.keymap.set("n", "<localleader>hs", gitsigns.stage_hunk, {
                buffer = bufnr,
                desc = "VCS: [h]unk [s]tage",
            })
            vim.keymap.set("v", "<localleader>hs", function()
                gitsigns.stage_hunk({ vim.fn.line("."), vim.fn.line("v") })
            end, {
                buffer = bufnr,
                desc = "VCS: [h]unk [s]tage",
            })
            vim.keymap.set("n", "<localleader>hS", gitsigns.stage_buffer, {
                buffer = bufnr,
                desc = "VCS: [h]unk [S]tage buffer",
            })
            -- Resetting changes
            vim.keymap.set("n", "<localleader>hr", gitsigns.reset_hunk, {
                buffer = bufnr,
                desc = "VCS: [h]unk [r]eset",
            })
            vim.keymap.set("v", "<localleader>hr", function()
                gitsigns.reset_hunk({ vim.fn.line("."), vim.fn.line("v") })
            end, {
                buffer = bufnr,
                desc = "VCS: [h]unk [r]eset",
            })
            vim.keymap.set("n", "<localleader>hR", gitsigns.reset_buffer, {
                buffer = bufnr,
                desc = "VCS: [h]unk [R]eset buffer",
            })
            -- Diff between hunk and index
            vim.keymap.set("n", "<localleader>hd", gitsigns.diffthis, {
                buffer = bufnr,
                desc = "VCS: [h]unk [d]iff",
            })
            vim.keymap.set("n", "<localleader>hD", function()
                gitsigns.diffthis("~")
            end, {
                buffer = bufnr,
                desc = "VCS: [h]unk [D]iff against HEAD",
            })

            -- Navigation
            vim.keymap.set("n", "]c", function()
                if vim.wo.diff then
                    vim.cmd.normal({ "]c", bang = true })
                else
                    gitsigns.nav_hunk("next", { target = "all" })
                end
            end, {
                buffer = bufnr,
                desc = "VCS: [n]ext [c]hange hunk",
            })
            vim.keymap.set("n", "[c", function()
                if vim.wo.diff then
                    vim.cmd.normal({ "[c", bang = true })
                else
                    gitsigns.nav_hunk("prev", { target = "all" })
                end
            end, {
                buffer = bufnr,
                desc = "VCS: [p]revious [c]hange hunk",
            })
        end,
    },
})
