local spec = require("ide.spec.builder")

-- Installed up front: mostly appears injected into Nix strings (`# perl`),
-- where no perl FileType fires to auto-install it.
spec.add({ "nvim-treesitter", opts = { ensure_installed = { "perl" } } })
