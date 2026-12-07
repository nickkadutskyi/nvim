local spec = require("ide.spec.builder")

-- Installed up front: mostly appears injected into bash as `awk '<program>'`
-- (see queries/bash/injections.scm), where no awk FileType fires.
spec.add({ "nvim-treesitter", opts = { ensure_installed = { "awk" } } })
