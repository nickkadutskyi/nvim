--- Responsive diffview layout, like hunk's `auto` layout mode: split (side by
--- side) diffs when the diff area is at least 160 columns wide, unified diffs
--- when it is narrower. The diff area is what the tab has left after a side
--- file panel, so toggling the panel can switch the layout too.
---
--- `toggle()` pins split or unified, like hunk's `1`/`2`; toggling onto the
--- layout that auto would pick for the current width returns to auto (`0`).

--- MODULE DEFINITION ----------------------------------------------------------

---@alias ide.DiffviewLayout.Mode "auto"|"split"|"unified"

---@class ide.DiffviewLayout
local M = {}
local I = {
    ---hunk's `DEFAULT_AUTO_SPLIT_MIN_WIDTH`
    auto_split_min_width = 160,
    layouts = { split = "diff2_horizontal", unified = "diff1_inline" },
    ---@type ide.DiffviewLayout.Mode
    mode = "auto",
    ---Width of a side panel that has not opened yet: diffview's default.
    fallback_panel_width = 35,
    setup_done = false,
}

---Width a side panel takes from the diff area, separator included.
---@param panel_conf table `file_panel` or `file_history_panel` config
---@param panel? table the open panel of a view
---@return integer
function I.panel_width(panel_conf, panel)
    if panel then
        if not panel:is_open() then
            return 0
        end
        local width = panel:get_width() or 0
        -- A panel at the top or bottom spans the whole tab and takes no width.
        return width < vim.o.columns and width + 1 or 0
    end

    local win = type(panel_conf.win_config) == "table" and panel_conf.win_config or {}
    local position = win.position or "left"
    if panel_conf.show == false or (position ~= "left" and position ~= "right") then
        return 0
    end
    return (type(win.width) == "number" and win.width or I.fallback_panel_width) + 1
end

---@param panel_conf table
---@param panel? table
---@return "split"|"unified"
function I.resolve(panel_conf, panel)
    if I.mode ~= "auto" then
        return I.mode
    end
    local width = vim.o.columns - I.panel_width(panel_conf, panel)
    return width >= I.auto_split_min_width and "split" or "unified"
end

---The view this module manages: a status or file history view, not a merge.
---@return table? view, table? panel_conf
function I.managed_view(view)
    local conf = require("diffview.config").get_config()
    if view:instanceof(require("diffview.scene.views.file_history.file_history_view").FileHistoryView) then
        return view, conf.file_history_panel
    end
    if view:instanceof(require("diffview.scene.views.diff.diff_view").DiffView) then
        local entry = view.cur_entry
        if not (entry and entry.kind == "conflicting") then
            return view, conf.file_panel
        end
    end
end

---Point diffview's default layouts at what auto picks now, so views opened
---next and files they load later start in the right layout.
function I.update_defaults()
    local conf = require("diffview.config").get_config()
    conf.view.default.layout = I.layouts[I.resolve(conf.file_panel)]
    conf.view.file_history.layout = I.layouts[I.resolve(conf.file_history_panel)]
end

---Switch the current tab's view to the layout auto picks for its width.
function I.sync()
    I.update_defaults()

    local view = require("diffview.lib").get_current_view()
    local managed, panel_conf = view and I.managed_view(view)
    if not managed or not managed.cur_layout then
        return
    end

    local name = I.layouts[I.resolve(panel_conf, managed.panel)]
    local current = (managed.cur_layout.name or ""):gsub("_pinned$", "")
    if current ~= name then
        require("diffview.actions").set_layout(name)()
    end
end

---Coalesce a burst of resize events, and the resizes the switch itself
---causes, into one sync.
function I.schedule_sync()
    if I.pending then
        return
    end
    I.pending = true
    vim.schedule(function()
        I.pending = false
        I.sync()
    end)
end

---Call after `require("diffview").setup()`.
function M.setup()
    if I.setup_done then
        return
    end
    I.setup_done = true

    I.update_defaults()

    local emitter = require("diffview.config").user_emitter
    emitter:on("view_opened", I.schedule_sync)
    emitter:on("view_enter", I.schedule_sync)

    require("ide.utils").autocmd.create({ "VimResized", "WinResized" }, {
        group = "ide.diffview-layout",
        callback = function()
            if require("diffview.lib").get_current_view() then
                I.schedule_sync()
            end
        end,
    })

    vim.api.nvim_create_user_command("DiffviewLayout", function(args)
        M.set_mode(args.args ~= "" and args.args or "auto")
    end, {
        nargs = "?",
        complete = function()
            return { "auto", "split", "unified" }
        end,
        desc = "Diffview: set the diff layout to auto, split or unified",
    })
end

---@param mode ide.DiffviewLayout.Mode
function M.set_mode(mode)
    if mode ~= "auto" and not I.layouts[mode] then
        vim.notify("Diff layout must be auto, split or unified", vim.log.levels.ERROR)
        return
    end
    I.mode = mode
    I.sync()
end

---Toggle the current view between split and unified, pinning it there; land
---on the layout auto would pick and auto takes over again.
function M.toggle()
    local view = require("diffview.lib").get_current_view()
    local managed, panel_conf = view and I.managed_view(view)
    if not managed or not managed.cur_layout then
        return
    end

    local shown = (managed.cur_layout.name or ""):gsub("_pinned$", "") == I.layouts.unified and "unified" or "split"
    local target = shown == "split" and "unified" or "split"

    I.mode = "auto"
    if I.resolve(panel_conf, managed.panel) ~= target then
        I.mode = target
    end
    I.sync()
    vim.notify(("Diff layout: %s"):format(I.mode == "auto" and "auto (" .. target .. ")" or target))
end

return M
