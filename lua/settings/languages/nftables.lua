local spec = require("ide.spec.builder")

-- nvim-treesitter has no nftables parser, so use a community grammar. It
-- commits no src/parser.c or grammar.json, so `generate` builds it from
-- grammar.js with tree-sitter-cli.
-- Installed up front because nftables mostly appears injected into Nix
-- strings (`/* nftables */ ''...''`), where no nftables FileType fires.
spec.add({
    "nvim-treesitter",
    ---@type ide.Opts.Treesitter
    opts = {
        ensure_installed = { "nftables" },
        custom_parsers = {
            nftables = {
                install_info = {
                    url = "https://github.com/acd407/tree-sitter-nftables",
                    revision = "32afd3418f9380f8c84b2d7f4ab8e68431bde5ee",
                    generate = true,
                    generate_from_json = false, -- the repo has grammar.js only
                    queries = "queries",
                },
                tier = 3,
                filetypes = { "nftables" },
            },
        },
    },
})
