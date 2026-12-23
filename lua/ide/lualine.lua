---@class ide.Lualine
local M = {}
local I = {}

---Macro recording status
---@return string
function M.component_macro_recording()
    return _G._editor_macro_recording and " " .. _G._editor_macro_recording or ""
end

---Gets the project abbreviation based on the current working directory
function M.project_abbreviation()
    -- Cache the project abbreviation
    if not _G._project_abbrev_cache then
        _G._project_abbrev_cache = {}
    end

    local cwd = vim.fn.getcwd()
    if _G._project_abbrev_cache[cwd] then
        return _G._project_abbrev_cache[cwd]
    end

    local projectName = vim.fs.basename(cwd)
    if projectName == "" then
        return "ø" -- Handle empty project name
    end

    -- Generate abbreviation
    local result
    local parts = {}
    for part in string.gmatch(projectName, "([^-_,%s.]+)") do
        table.insert(parts, part)
    end

    if #parts == 0 then
        -- Only special characters in project name
        result = string.upper(string.sub(projectName, 1, 1))
    elseif #parts == 1 then
        -- Single word project name, use first two characters
        local word = parts[1]
        if #word == 1 then
            result = string.upper(word)
        else
            result = string.upper(string.sub(word, 1, 1)) .. string.upper(string.sub(word, 2, 2))
        end
    else
        -- Multi-word project name
        -- Get first letter of first and last words
        result = string.upper(string.sub(parts[1], 1, 1)) .. string.upper(string.sub(parts[#parts], 1, 1))
    end

    -- Cache and return
    _G._project_abbrev_cache[cwd] = result
    return result
end

--- Show icon if there are unsaved buffers
function M.gitstat_subsec_has_unsaved_buffers()
    _G._buffer_modified_count = _G._buffer_modified_count or 0
    _G._buffer_modified_last_check_time = _G._buffer_modified_last_check_time or 0
    local current_time = vim.loop.now()
    if current_time - _G._buffer_modified_last_check_time > 500 then
        local count, _ = I.count_modified_buffers()
        _G._buffer_modified_count = count
        _G._buffer_modified_last_check_time = current_time
    end

    if _G._buffer_modified_count > 0 then
        return "󰽃"
    end
    return ""
end

--- INTERNAL FUNCTIONS ---------------------------------------------------------

---Checks if buffer modifiable, listed and not a special buffer
---@param buffer number
---@param excluded_filetypes? table<string, boolean>
---@param include_filetypes? table<string, boolean>
function I.should_track_buffer(buffer, excluded_filetypes, include_filetypes)
    excluded_filetypes = excluded_filetypes or { qf = true, help = true, NvimTree = true, fzf = true, netrw = true }
    include_filetypes = include_filetypes or {}

    -- Skip non-listed or non-loaded buffers
    if not vim.api.nvim_get_option_value("buflisted", { buf = buffer }) or not vim.api.nvim_buf_is_loaded(buffer) then
        return false, "not listed"
    end

    -- Skip non-modifiable buffers
    if not vim.api.nvim_get_option_value("modifiable", { buf = buffer }) then
        return false, "not modifiable"
    end

    -- Check if included or skip excluded filetypes
    local filetype = vim.api.nvim_get_option_value("filetype", { buf = buffer })
    if excluded_filetypes[filetype] then
        return false, "excluded filetype: " .. filetype
    end

    if not vim.tbl_isempty(include_filetypes) then
        -- If include_filetypes is not empty, check if the filetype is in it
        if not include_filetypes[filetype] then
            return false,
                "not in include_filetypes: " .. filetype .. " (available: " .. vim.inspect(include_filetypes) .. ")"
        end
    end

    return true
end

-- Update buffer_states and count modified buffers
function I.count_modified_buffers()
    local unsaved = 0
    local new_unsaved = 0
    local new_buffers = 0
    local total_buffers = 0
    local cwd = vim.fn.getcwd()
    local buffers = vim.api.nvim_list_bufs()
    local new_buffer_states = {}

    for _, buffer in ipairs(buffers) do
        if I.should_track_buffer(buffer) then
            local is_modified = vim.api.nvim_get_option_value("modified", { buf = buffer })
            local filename = vim.api.nvim_buf_get_name(buffer)

            -- Only compute these values if we actually need them
            local is_empty_initial_buffer = false
            if not is_modified and filename ~= "" then
                local filename_resolved = vim.fn.resolve(filename)
                local line_count = vim.api.nvim_buf_line_count(buffer)
                is_empty_initial_buffer = (filename_resolved == cwd and line_count <= 1)
            end

            if not is_empty_initial_buffer then
                total_buffers = total_buffers + 1

                if is_modified then
                    if filename == "" then
                        -- Unnamed buffer that's been modified
                        new_unsaved = new_unsaved + 1
                    else
                        -- Existing file with unsaved changes
                        unsaved = unsaved + 1
                    end
                elseif filename ~= "" and not vim.loop.fs_stat(filename) then
                    -- Buffer has a name but file doesn't exist on disk yet
                    new_buffers = new_buffers + 1
                end

                -- Cache the state
                new_buffer_states[buffer] = {
                    modified = is_modified,
                    filename = filename,
                }
            end
        end
    end

    local buffer_states = new_buffer_states
    local buffer_modified_count = unsaved + new_unsaved + new_buffers
    return buffer_modified_count, buffer_states
end

return M
