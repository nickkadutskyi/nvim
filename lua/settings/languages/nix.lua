local spec = require("ide.spec.builder")

spec.add({ "nvim-treesitter", opts = { ensure_installed = { "nix" } } })
spec.add({
    "conform.nvim",
    ---@type ide.Opts.Conform
    opts = {
        formatters_by_ft = {
            nix = { { "nixfmt", nil, nil, true } },
        },
        conform_opts = {
            formatters = {
                nixfmt = {
                    args = function(_, ctx)
                        local args = {}
                        local editorconfig = vim.fs.find(".editorconfig", { path = ctx.dirname, upward = true })[1]
                        local has_editorconfig = editorconfig ~= nil

                        if has_editorconfig then
                            -- Use grep to find the line containing max_line_length
                            local result = vim.system({
                                "grep",
                                "max_line_length",
                                editorconfig,
                            }):wait()
                            if result.code == 0 then
                                local line = result.stdout
                                ---@type string
                                local len = line ~= nil and line:match("max_line_length%s*=%s*(%d+)") or "120"
                                args = { "-w", len }
                            end
                        end
                        return args
                    end,
                },
            },
        },
    },
})

--- LSP ------------------------------------------------------------------------

-- nib lints and fixes. nixd does the rest, since it knows the options of
-- nix-darwin and Home Manager. Both servers can do most of the other's work, so
-- each has its duplicates turned off below.

--- Finds the root, but skips buffers like diffview's `diffview:///…/:0:/file.nix`:
--- nixd rejects non-`file://` URIs and errors on every request.
---@param markers string[]
local function root_dir(markers)
    return function(bufnr, on_dir)
        if vim.api.nvim_buf_get_name(bufnr):match("^%a[%w+.-]*://") then
            return
        end
        on_dir(vim.fs.root(bufnr, markers))
    end
end

--- Option sets of this machine from nixos-config, for nixd's completion and hover.
--- NixOS options come from <nixpkgs> when the machine isn't listed here.
---@return table<string, {expr: string}>?
local function nixd_options()
    local repo = vim.fs.normalize("~/Developer/nixos-config")
    local host = vim.fn.hostname():match("^[^.]+")
    if not host or not vim.uv.fs_stat(repo .. "/flake.nix") then
        return nil
    end
    local is_mac = vim.fn.has("mac") == 1
    local options = ('(builtins.getFlake "%s").%s."%s".options'):format(
        repo,
        is_mac and "darwinConfigurations" or "nixosConfigurations",
        host
    )
    return {
        [is_mac and "darwin" or "nixos"] = { expr = options },
        home_manager = { expr = options .. ".home-manager.users.type.getSubOptions []" },
    }
end

spec.add({
    "nvim-lspconfig",
    ---@type ide.Opts.Lsp
    opts = {
        clients = {
            ["nixd"] = {
                nix_pkg = "nixd",
                root_dir = root_dir({ "flake.nix", ".git" }),
                handlers = {
                    -- nib reports the same problems, and unlike nixd it doesn't
                    -- complain about unused arguments of modules
                    ["textDocument/publishDiagnostics"] = function(...)
                        if vim.fn.executable("nib") == 0 then
                            vim.lsp.diagnostic.on_publish_diagnostics(...)
                        end
                    end,
                },
                settings = {
                    nixd = {
                        nixpkgs = { expr = "import <nixpkgs> { }" },
                        formatting = {
                            command = { "nixfmt" },
                        },
                        options = nixd_options(),
                    },
                },
            },
            -- Projects configure it in .nib.toml
            ["nib"] = {
                cmd = { "nib", "lsp" },
                nix_pkg = false, -- not in nixpkgs, nixos-config installs it
                filetypes = { "nix" },
                root_dir = root_dir({ { ".nib.toml", ".nib" }, "flake.nix", ".git" }),
                on_init = function(client)
                    for _, capability in ipairs({
                        "completionProvider",
                        "definitionProvider",
                        "documentFormattingProvider",
                        "documentHighlightProvider",
                        "documentLinkProvider",
                        "documentSymbolProvider",
                        "foldingRangeProvider",
                        "hoverProvider",
                        "inlayHintProvider",
                        "referencesProvider",
                        "renameProvider",
                    }) do
                        client.server_capabilities[capability] = nil
                    end
                end,
            },
        },
    },
})
