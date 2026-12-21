local spec = require("ide.spec.builder")
local pack = require("ide.pack")

-- 0 Commit (Compose a commit, stage/unstage hunks/files)
-- 1 Project (Project view/Explorer)
vim.keymap.set("n", "<leader>oe", require("ide.netrw").toggle_vim_explorer_float, {
    desc = "Project: [o]pen [p]roject tool window.",
})
vim.keymap.set("n", "<leader>op", function()
    if Snacks.picker.get({ source = "explorer" })[1] == nil then
        Snacks.picker.explorer({ auto_close = true })
    elseif Snacks.picker.get({ source = "explorer" })[1]:is_focused() == true then
        Snacks.picker.explorer({ auto_close = true })
    elseif Snacks.picker.get({ source = "explorer" })[1]:is_focused() == false then
        Snacks.picker.get({ source = "explorer" })[1]:focus()
    end
end, {
    desc = "Project: [o]pen [p]roject tool window.",
})
-- 2 Bookmarks
spec.add({
    "harpoon",
    keys = {
        {
            lhs = { "<C-e>", "<leader>ob" },
            rhs = function()
                local harpoon = require("harpoon")
                local opts = {
                    title = " Bookmarks ",
                    title_pos = "center",
                    ui_max_width = 75,
                }
                if pack.is_loaded("jb.nvim") then
                    opts.border = require("jb.borders").borders.dialog.default_box_header_shadowed
                end
                harpoon.ui:toggle_quick_menu(harpoon:list(), opts)
            end,
            desc = "Bookmarks: [o]pen [b]ookmarks",
        },
    },
})

-- 5 Debug (DAP)
-- 6 Problems (Displays detected problems)
spec.add({
    "trouble.nvim",
    keys = {
        {
            desc = "Problems: [t]oggle [p]roblem tool window",
            lhs = { "<localleader>tp" },
            rhs = function()
                require("trouble").open("document_diagnostics")
            end,
        },
        {
            desc = "Problems: [t]oggle [p]roblem tool window",
            lhs = { "<leader>tp" },
            rhs = function()
                require("trouble").open("workspace_diagnostics")
            end,
        },
    },
})
-- 7 Structure (Overview of a class or struct etc.)
spec.add({
    "folke/trouble.nvim",
    keys = {
        {
            desc = "Structure: [a]ctivate [s]tructure",
            lhs = { "<localleader>as" },
            rhs = function()
                require("trouble").open("symbols")
            end,
        },
    },
})
-- 8 Services (DB, Docker, Podman etc.)
-- 9 Git (Git Log)
---Views opened by the toggles below, one per kind.
---@type table<string, { view: table, subject?: string }>
local toggled = {}

---Toggle the diffview tab of one kind without touching the other kinds:
---close it from inside its tab, jump to it from any other tab, and open it
---when there is none.
---@param kind string
---@param cmd string
---@param subject? string Reopen the view when it was opened for another subject.
local function toggle_diffview(kind, cmd, subject)
    local diffview, lib = require("diffview"), require("diffview.lib")
    local open = toggled[kind]
    if open and not lib.has_view(open.view) then
        open = nil
    end

    if open and open.view.tabpage == vim.api.nvim_get_current_tabpage() then
        diffview.close()
        return
    end
    if open and open.subject == subject then
        vim.api.nvim_set_current_tabpage(open.view.tabpage)
        return
    end
    if open then
        diffview.close(open.view.tabpage)
    end

    local views = #lib.views
    vim.cmd(cmd)
    local view = lib.get_current_view()
    if view and #lib.views > views then
        toggled[kind] = { view = view, subject = subject }
    end
end
spec.add({
    "dlyongemallo/diffview-plus.nvim",
    keys = {
        {
            desc = "VCS: [t]oggle [v]cs [l]og for current file",
            lhs = { "<localleader>tvl" },
            rhs = function()
                -- In a diffview tab `%` is not a file: use the entry shown or selected.
                local view = require("diffview.lib").get_current_view()
                local file = vim.api.nvim_buf_get_name(0)
                if view then
                    local ok, entry = pcall(view.infer_cur_file, view)
                    file = ok and entry and entry.absolute_path or ""
                end
                if file == "" then
                    vim.notify("No file to show the log for", vim.log.levels.WARN)
                    return
                end
                toggle_diffview("file_log", "DiffviewFileHistory " .. vim.fn.fnameescape(file), file)
            end,
        },
        {
            desc = "VCS: [t]oggle [v]cs [l]og",
            lhs = { "<leader>tvl" },
            rhs = function()
                toggle_diffview("log", "DiffviewFileHistory")
            end,
        },
        {
            desc = "VCS: [t]oggle [v]cs [s]tatus",
            lhs = { "<leader>tvs" },
            rhs = function()
                toggle_diffview("status", "DiffviewOpen")
            end,
        },
    },
})
