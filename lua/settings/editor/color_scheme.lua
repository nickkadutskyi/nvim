local spec = require("ide.spec.builder")

--- OPTIONS --------------------------------------------------------------------

-- Limits syntax highlighting columns in case of long lines
vim.opt.synmaxcol = 500
-- RGB colors
vim.opt.termguicolors = true

--- PLUGINS --------------------------------------------------------------------

spec.add({
    "jb.nvim",
    after = function()
        require("jb").setup({
            transparent = false,
            integrations = { ghostty = false, fff = true },
        })

        -- Enable color scheme
        vim.cmd("colorscheme jb")
        require("ide.appearance").setup()
    end,
})

spec.add({
    "nvim-treesitter",
    ---@type ide.Opts.Treesitter
    opts = {
        -- Previous ensure installed
        ensure_installed = { "comment", "vim", "vimdoc", "editorconfig", "sql", "regex", "http" },
        syntax_map = { ["tiltfile"] = "starlark" },
        auto_install = true, -- Automatically install missing parsers
        sync_install = false, -- Install parsers synchronously
        highlight = { enable = true },
        indent = { enable = true },
    },
})
