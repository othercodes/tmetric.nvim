-- Open the TMetric TUI in a floating window and start or stop timers from
-- Neovim. Every call runs the `tmetric` command-line tool.

local M = {}

---@class tmetric.Config
---@field cmd string The tmetric executable.
---@field win table Window options for Snacks.terminal (see `:h snacks-win`).

---@type tmetric.Config
local defaults = { cmd = "tmetric", win = {} }

---@type tmetric.Config
M.config = vim.deepcopy(defaults)

--- Overrides the default configuration. Calling it is optional.
---@param opts? table
function M.setup(opts)
  local config = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})
  vim.validate("cmd", config.cmd, "string")
  vim.validate("win", config.win, "table")
  M.config = config
end

---@param msg string
---@param level? integer
local function notify(msg, level)
  vim.notify(vim.trim(msg), level or vim.log.levels.INFO, { title = "tmetric" })
end

--- Reports whether the executable is there, and says so when it is not.
---@return boolean
local function installed()
  if vim.fn.executable(M.config.cmd) == 1 then
    return true
  end
  notify(M.config.cmd .. " not found: install it with `brew install othercodes/tap/tmetric`", vim.log.levels.ERROR)
  return false
end

--- Runs tmetric with args and calls on_done with its output on success. The
--- CLI writes messages such as "Started …" to stderr, so both streams count.
---@param args string[]
---@param on_done fun(output: string)
local function run(args, on_done)
  if not installed() then
    return
  end
  vim.system(
    vim.list_extend({ M.config.cmd }, args),
    { text = true },
    vim.schedule_wrap(function(result)
      local output = (result.stdout or "") .. (result.stderr or "")
      if result.code ~= 0 then
        notify(output, vim.log.levels.ERROR)
        return
      end
      on_done(output)
    end)
  )
end

---@param seconds integer
---@return string
local function duration(seconds)
  local hours, minutes = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)
  if hours == 0 then
    return minutes .. "m"
  end
  return ("%dh%02dm"):format(hours, minutes)
end

--- Calls on_done with a description of the running timer, or nil.
---@param on_done fun(running: string?)
local function running(on_done)
  run({ "timer", "status", "--json" }, function(output)
    local status = vim.json.decode(output)
    if not status.running then
      return on_done(nil)
    end
    local entry, what = status.entry, ('"%s"'):format(status.entry.note or "")
    if type(entry.project) == "table" then
      what = what .. " · " .. entry.project.name
    end
    on_done(what .. " (" .. duration(status.elapsed_seconds) .. ")")
  end)
end

---@param question string
---@return boolean
local function confirm(question)
  return vim.fn.confirm(question, "&Yes\n&No", 2) == 1
end

--- Opens `tmetric ui` in a floating terminal; again hides or shows it.
function M.open()
  local ok, snacks = pcall(require, "snacks")
  if not ok then
    notify("tmetric.nvim needs snacks.nvim (folke/snacks.nvim)", vim.log.levels.ERROR)
    return
  end
  if installed() then
    snacks.terminal({ M.config.cmd, "ui" }, { win = M.config.win })
  end
end

---@class tmetric.Project
---@field id integer
---@field name string
---@field client? { name: string }

---@param project tmetric.Project
---@return string
local function project_label(project)
  if project.id == 0 then
    return "(no project)"
  end
  return project.client and (project.name .. " · " .. project.client.name) or project.name
end

--- Starts a timer: asks for a description, then a project, and before it
--- stops a running timer. Cancelling either question starts nothing.
function M.start()
  vim.ui.input({ prompt = "Description: " }, function(note)
    if note == nil then
      return
    end
    run({ "projects", "list", "--json" }, function(output)
      local projects = vim.json.decode(output)
      table.insert(projects, 1, { id = 0, name = "" })
      vim.ui.select(projects, { prompt = "Project", format_item = project_label }, function(project)
        if project == nil then
          return
        end
        local args = { "timer", "start", note, "--yes" }
        if project.id ~= 0 then
          vim.list_extend(args, { "--project", tostring(project.id) })
        end
        running(function(what)
          if what and not confirm(("Stop %s and start %q?"):format(what, note)) then
            return
          end
          run(args, notify)
        end)
      end)
    end)
  end)
end

--- Stops the running timer, after asking.
function M.stop()
  running(function(what)
    if not what then
      notify("No timer running.")
    elseif confirm("Stop " .. what .. "?") then
      run({ "timer", "stop", "--yes" }, notify)
    end
  end)
end

--- Shows the running timer.
function M.status()
  run({ "timer", "status" }, notify)
end

--- The subcommands of :Tmetric.
---@type table<string, fun(args: string)>
M.commands = {
  ui = M.open,
  start = M.start,
  stop = M.stop,
  status = M.status,
}

return M
