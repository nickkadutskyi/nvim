local spec = require("ide.spec.builder")

spec.add({ "nvim-treesitter", opts = { ensure_installed = { "markdown", "markdown_inline" } } })

require("ide.markdown_preview").setup({
    actions = {
        edit_preview = { command = "MdEditPreview", key = "<leader>me" },
        preview = { command = "MdPreview", key = "<leader>mp" },
        close = { command = "MdClose", key = "<leader>mc" },
    },
    program = "markdown-preview",
    -- The ones the program accepts
    extensions = { "md", "markdown", "mdown", "mkd", "mkdn", "mdx" },
    sync_scroll = true,
})
