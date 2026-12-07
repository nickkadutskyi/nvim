local spec = require("ide.spec.builder")

-- nvim-treesitter has no Apache httpd parser, so use a community grammar.
-- Registered for the `apache` filetype, so `# apache` strings in Nix files and
-- httpd.conf/.htaccess buffers use it. Installed up front for the Nix strings,
-- where no apache FileType fires.
-- The grammar's highlights.scm makes its directive matches case-insensitive with
-- PCRE's `(?i)`, which Vim regexes (used by #match?) reject, so every match
-- errors. Load it with Vim's `\v\c` instead. Runs at startup, so a fresh install
-- needs a restart.
local query_file = vim.api.nvim_get_runtime_file("queries/apacheconf/highlights.scm", false)[1]
if query_file then
    local text = table.concat(vim.fn.readfile(query_file), "\n"):gsub('"%(%?i%)', '"\\\\v\\\\c')
    vim.treesitter.query.set("apacheconf", "highlights", text)
end

spec.add({
    "nvim-treesitter",
    ---@type ide.Opts.Treesitter
    opts = {
        ensure_installed = { "apacheconf" },
        custom_parsers = {
            apacheconf = {
                install_info = {
                    url = "https://github.com/prigaux/tree-sitter-apacheconf",
                    revision = "a3c5f64c7afa88b5fb70ae18043e042e3e840113",
                    queries = "queries",
                },
                tier = 3,
                filetypes = { "apache" },
            },
        },
    },
})
