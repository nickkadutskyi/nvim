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

--- Finds the root, but skips buffers that aren't files on disk, like diffview's
--- `diffview:///…/:0:/file.nix`.
---@param markers (string|string[])[]
local function root_dir(markers)
    return function(bufnr, on_dir)
        if vim.api.nvim_buf_get_name(bufnr):match("^%a[%w+.-]*://") then
            return
        end
        on_dir(vim.fs.root(bufnr, markers))
    end
end

spec.add({
    "nvim-lspconfig",
    ---@type ide.Opts.Lsp
    opts = {
        clients = {
            -- Projects configure it in .nib.toml
            ["nib"] = {
                cmd = { "nib", "lsp" },
                nix_pkg = false, -- not in nixpkgs, nixos-config installs it
                filetypes = { "nix" },
                root_dir = root_dir({ { ".nib.toml", ".nib" }, "flake.nix", ".git" }),
            },
        },
    },
})
