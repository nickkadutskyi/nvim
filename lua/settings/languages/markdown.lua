local spec = require("ide.spec.builder")

spec.add({ "nvim-treesitter", opts = { ensure_installed = { "markdown", "markdown_inline" } } })

require("ide.markdown_preview").setup({
    command = "MarkdownPreview",
    key = "<leader>om",
    program = "markdown-preview",
    -- The ones the program accepts
    extensions = { "md", "markdown", "mdown", "mkd", "mkdn", "mdx" },
    sync_scroll = true,
})
