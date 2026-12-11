local utils = require("ide.utils")
local spec = require("ide.spec.builder")

--- OPTIONS --------------------------------------------------------------------

--- MAPPINGS -------------------------------------------------------------------

-- Neovim 0.13 provides the all-lines text object natively.
if vim.fn.has("nvim-0.13") == 0 then
    vim.keymap.set({ "x", "o" }, "al", ":<C-u>normal! ggVG<CR>", { desc = "All lines", silent = true })
end

--- Extend Selection
utils.run.now_if_arg_or_deferred(function()
    vim.keymap.set("n", "<A-Up>", function()
        vim.cmd("normal! v")
        vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("an", true, false, true), "x", false)
    end, { desc = "Increment selection" })
    vim.keymap.set("x", "<A-Up>", function()
        vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("an", true, false, true), "x", false)
    end, { desc = "Increment selection" })
    vim.keymap.set("x", "<A-Down>", function()
        vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("in", true, false, true), "x", false)
    end, { desc = "Decrement selection" })
end)

-- Select by scope
spec.add({
    "nvim-treesitter-textobjects",
    keys = {
        {
            mode = { "x", "o" },
            lhs = "am",
            rhs = function()
                require("nvim-treesitter-textobjects.select").select_textobject("@function.outer", "textobjects")
            end,
        },
        {
            mode = { "x", "o" },
            lhs = "im",
            rhs = function()
                require("nvim-treesitter-textobjects.select").select_textobject("@function.inner", "textobjects")
            end,
        },
        {
            mode = { "x", "o" },
            lhs = "ac",
            rhs = function()
                require("nvim-treesitter-textobjects.select").select_textobject("@class.outer", "textobjects")
            end,
        },
        {
            mode = { "x", "o" },
            lhs = "ic",
            rhs = function()
                require("nvim-treesitter-textobjects.select").select_textobject("@class.inner", "textobjects")
            end,
        },
        {
            mode = { "x", "o" },
            lhs = "as",
            rhs = function()
                require("nvim-treesitter-textobjects.select").select_textobject("@local.scope", "textobjects")
            end,
        },
    },
})

-- Move by scope
spec.add({
    "nvim-treesitter-textobjects",
    keys = {
        {
            mode = { "n", "x", "o" },
            lhs = "]m",
            rhs = function()
                require("nvim-treesitter-textobjects.move").goto_next_start("@function.outer", "textobjects")
            end,
        },
        {
            mode = { "n", "x", "o" },
            lhs = "]]",
            rhs = function()
                require("nvim-treesitter-textobjects.move").goto_next_start("@class.outer", "textobjects")
            end,
        },
        {
            mode = { "n", "x", "o" },
            lhs = "]M",
            rhs = function()
                require("nvim-treesitter-textobjects.move").goto_next_end("@function.outer", "textobjects")
            end,
        },
        {
            mode = { "n", "x", "o" },
            lhs = "][",
            rhs = function()
                require("nvim-treesitter-textobjects.move").goto_next_end("@class.outer", "textobjects")
            end,
        },
        {
            mode = { "n", "x", "o" },
            lhs = "[m",
            rhs = function()
                require("nvim-treesitter-textobjects.move").goto_previous_start("@function.outer", "textobjects")
            end,
        },
        {
            mode = { "n", "x", "o" },
            lhs = "[[",
            rhs = function()
                require("nvim-treesitter-textobjects.move").goto_previous_start("@class.outer", "textobjects")
            end,
        },
    },
})

utils.run.now_if_arg_or_deferred(function()
    -- Control what happens to the register when deleting, changing, and pasting
    -- When deleting string don't add it to the register
    vim.keymap.set("n", "<leader>d", '"_d', { desc = "Delete without yanking" })
    vim.keymap.set("v", "<leader>d", '"_d', { desc = "Delete without yanking" })
    vim.keymap.set("n", "<leader>D", '"_D', { desc = "Delete until end without yanking" })
    vim.keymap.set("v", "<leader>D", '"_D', { desc = "Delete until end without yanking" })
    -- When changing string don't add it to the register
    vim.keymap.set("n", "<leader>c", '"_c', { desc = "Change without yanking" })
    vim.keymap.set("v", "<leader>c", '"_c', { desc = "Change without yanking" })
    vim.keymap.set("n", "<leader>C", '"_C', { desc = "Change until end without yanking" })
    vim.keymap.set("v", "<leader>C", '"_C', { desc = "Change until end without yanking" })
    -- When deleting a character don't add it to the register
    vim.keymap.set("n", "<leader>x", '"_x', { desc = "Delete character without yanking" })
    vim.keymap.set("v", "<leader>x", '"_x', { desc = "Delete character without yanking" })

    -- When pasting over a selection don't add selection to the register
    vim.keymap.set("x", "<leader>p", '"_dP', { desc = "Paste over selection without yanking" })
    -- Yank and paste to system clipboard
    -- Yank to system clipboard
    vim.keymap.set("n", "<leader>y", '"+y', { desc = "Yank to system clipboard" })
    vim.keymap.set("v", "<leader>y", '"+y', { desc = "Yank to system clipboard" })
    vim.keymap.set("n", "<leader>Y", '"+Y', { desc = "Yank line to system clipboard" })
    -- Paste from system clipboard
    -- vim.keymap.set('n', '<leader>p', '"+p', { desc = 'Paste from system clipboard' }) -- commented out as in original
    vim.keymap.set("n", "<leader>P", '"+P', { desc = "Paste before from system clipboard" })
    vim.keymap.set("x", "<leader>P", '"+P', { desc = "Paste before from system clipboard" })

    -- Move cursor down half a page
    -- vim.keymap.set('n', '<C-d>', '<C-d>zz', { desc = 'Move down half page and center' })
    -- Move cursor half a page down and centers cursor unless it's end of file then scroll 3 lines past the end of file
    vim.keymap.set("n", "<C-d>", function()
        if vim.fn.line("$") - vim.fn.line(".") - vim.fn.line("w$") + vim.fn.line("w0") > 0 then
            return "<C-d>zz"
        else
            return "<C-d>zb<C-e><C-e><C-e>"
        end
    end, { expr = true, desc = "Smart half page down" })
    -- Move cursor up half page and center window
    vim.keymap.set("n", "<C-u>", "<C-u>zz", { desc = "Move up half page and center" })
    -- Go to next search occurrence and center window
    vim.keymap.set("n", "n", "nzzzv", { desc = "Next search result and center" })
    -- Go to previous search occurrence and center window
    vim.keymap.set("n", "N", "Nzzzv", { desc = "Previous search result and center" })

    -- Code Editing
    -- Move highlighted Code
    vim.keymap.set("n", "<S-Down>", ":m .+1<CR>==", { desc = "Move line down" })
    vim.keymap.set("n", "<S-Up>", ":m .-2<CR>==", { desc = "Move line up" })
    vim.keymap.set("i", "<S-Down>", "<Esc>:m .+1<CR>==gi", { desc = "Move line down" })
    vim.keymap.set("i", "<S-Up>", "<Esc>:m .-2<CR>==gi", { desc = "Move line up" })
    vim.keymap.set("v", "<S-Down>", ":m '>+1<CR>gv=gv", { desc = "Move selection down" })
    vim.keymap.set("v", "<S-Up>", ":m '<-2<CR>gv=gv", { desc = "Move selection up" })
end)
