--- MODULE DEFINITION ----------------------------------------------------------

---@class ide.Git
local M = {}

function M.git_status(path, callback)
    -- Create a temporary buffer for job output
    local output = ""

    -- Build the git command to check file status
    local cmd = { "git", "status", "--porcelain", "--ignored", path }

    -- Create the job
    local job_id = vim.fn.jobstart(cmd, {
        stdout_buffered = true,
        on_stdout = function(_, data)
            if data then
                output = table.concat(data, "\n")
            end
        end,
        on_exit = function(_, exit_code)
            -- Parse the git status output
            local status_code = ""
            if exit_code == 0 and output ~= "" then
                -- Get the first two characters which represent the status code
                status_code = output:sub(1, 2)
            end

            -- Call the callback with the result
            if callback then
                callback(status_code, exit_code)
            end
        end,
    })

    -- Check if job creation was successful
    if job_id <= 0 then
        vim.notify("Failed to start git status check", vim.log.levels.ERROR)
        if callback then
            callback("", -1)
        end
    end
end

function M.set_git_status_hl(bufnr)
    local bufnr_valid = vim.api.nvim_buf_is_valid(bufnr)
    local file = bufnr_valid and vim.fn.fnamemodify(vim.fn.bufname(bufnr), ":p") or nil
    local on_disk = file ~= nil and vim.fn.filereadable(file) == 1
    -- A file deleted outside of Neovim still has a buffer and a git status
    local is_missing = file ~= nil and file ~= "" and vim.bo[bufnr].buftype == "" and not vim.uv.fs_stat(file)
    if file and (on_disk or is_missing) then
        local cwd = vim.fn.getcwd()
        local is_in_cwd = file:find(cwd, 1, true) == 1
        if is_in_cwd then
            local path_stat = vim.loop.fs_stat(file)
            if is_missing or (path_stat and path_stat.type == "file") then
                M.git_status(file, function(status_code)
                    local still_bufnr_valid = vim.api.nvim_buf_is_valid(bufnr)
                    if not still_bufnr_valid then
                        return
                    end
                    if status_code == "??" then
                        vim.b[bufnr].custom_git_status_hl = "VCS_Unknown_StatusLine"
                    elseif status_code == "!!" then
                        vim.b[bufnr].custom_git_status_hl = "VCS_Ignored_StatusLine"
                    elseif status_code:match("^[^DU]D") then
                        vim.b[bufnr].custom_git_status_hl = "VCS_DeletedFromFileSystem_StatusLine"
                    elseif status_code:match("^A[^A]") then
                        vim.b[bufnr].custom_git_status_hl = "VCS_Added_StatusLine"
                    elseif status_code:match("^D ") then
                        vim.b[bufnr].custom_git_status_hl = "VCS_Deleted_StatusLine"
                    elseif status_code:match("[MT]") then
                        vim.b[bufnr].custom_git_status_hl = "VCS_Modified_StatusLine"
                    elseif status_code:match("[R]") then
                        vim.b[bufnr].custom_git_status_hl = "VCS_Renamed_StatusLine"
                    elseif status_code:match("[UDA]") then
                        vim.b[bufnr].custom_git_status_hl = "VCS_MergedWithConflicts_StatusLine"
                    else
                        vim.b[bufnr].custom_git_status_hl = "StatusLine"
                    end
                    local ok, lualine = pcall(require, "lualine")
                    if ok and bufnr == vim.fn.bufnr() then
                        lualine.refresh()
                    end
                end)
            end
        elseif on_disk then -- Not in the current project
            vim.b[bufnr].custom_git_status_hl = "Appearance_FileColors_NonProjectFile"
            local ok, lualine = pcall(require, "lualine")
            if ok and bufnr == vim.fn.bufnr() then
                lualine.refresh()
            end
        end
    end
end

return M
