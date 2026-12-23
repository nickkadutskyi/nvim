---@class ide.Utils.Autocmd
local M = {}
local I = {}

--- Create an autocmd for normal events, custom `ide.events`, or a mix of both.
--- A mix makes two autocmds, so `once` applies to each of them separately.
---@param event vim.api.keyset.events|vim.api.keyset.events[]|ide.events|ide.events[] event(s) to trigger autocmd
---@param opts vim.api.keyset.create_autocmd `pattern` only filters the normal events
---@param group_opts? vim.api.keyset.create_augroup
---@return integer|false # autocmd id, or false if there were no events
---@return integer? # id for the custom events when both kinds are given
function M.create(event, opts, group_opts)
    local resolved = I.resolve_events(event)

    if #resolved == 0 then
        vim.notify(
            "No valid events resolved from input: " .. vim.inspect(event),
            vim.log.levels.WARN,
            { title = "ide.Utils.Autocmd.create()" }
        )
        return false
    end

    -- Custom events are "User" events with a pattern. Keep them apart from the
    -- others, because a pattern applies to every event registered in one call.
    local events, custom_events, custom_patterns = {}, {}, {}
    for _, r in ipairs(resolved) do
        if r.pattern then
            table.insert(custom_events, r.event)
            table.insert(custom_patterns, r.pattern)
        else
            table.insert(events, r.event)
        end
    end

    group_opts = group_opts or {}

    if not opts.group then
        opts.group = vim.api.nvim_create_augroup("ide.utils.autocmd", { clear = false })
    end
    if type(opts.group) == "string" then
        ---@diagnostic disable-next-line: param-type-mismatch
        opts.group = vim.api.nvim_create_augroup(opts.group, group_opts)
    end

    opts.desc = opts.desc or "ide.utils autocmd"

    local ids = {}
    if #events > 0 then
        table.insert(ids, vim.api.nvim_create_autocmd(events, opts))
    end
    if #custom_events > 0 then
        local custom_opts = vim.tbl_extend("force", opts, { pattern = custom_patterns })
        table.insert(ids, vim.api.nvim_create_autocmd(vim.list.unique(custom_events), custom_opts))
    end

    return unpack(ids)
end

--- INTERNAL DATA --------------------------------------------------------------

-- Defines custom events
---@class (exact) Dictionary<Event>: { [Event]: {event: "User", pattern: Event} }
---@type Dictionary<ide.events>
I.events = {}
I.events.IdeDeferred = { event = "User", pattern = "IdeDeferred" }
I.events.IdeDone = { event = "User", pattern = "IdeDone" }
I.events.PackBefore = { event = "User", pattern = "PackBefore" }
I.events.PackLoad = { event = "User", pattern = "PackLoad" }

--- INTERNAL FUNCTIONS ---------------------------------------------------------

---@param event string|string[] event name(s) or custom event key(s) to resolve
---@return table<{ event: string, pattern?: string }> resolved event definitions
function I.resolve_events(event)
    if type(event) == "string" then
        local resolved = I.events[event] or { event = event }
        return { resolved }
    elseif type(event) == "table" then
        local events = {}
        for _, e in ipairs(event) do
            local resolved = I.resolve_events(e)
            for _, r in ipairs(resolved) do
                events[#events + 1] = r
            end
        end
        return events
    else
        error("ide.utils.autocmd: Invalid event type: " .. type(event))
    end
end
return M
