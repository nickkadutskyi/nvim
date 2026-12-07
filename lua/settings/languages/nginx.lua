local spec = require("ide.spec.builder")

-- Installed up front: mostly appears injected into Nix strings (`# nginx`),
-- where no nginx FileType fires to auto-install it.
spec.add({ "nvim-treesitter", opts = { ensure_installed = { "nginx" } } })
