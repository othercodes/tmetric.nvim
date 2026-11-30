-- Commands and <Plug> mappings only: the plugin itself loads on first use.
if vim.g.loaded_tmetric then
  return
end
vim.g.loaded_tmetric = true

vim.api.nvim_create_user_command("Tmetric", function(opts)
  local name, args = opts.args:match("^%s*(%S*)%s*(.-)%s*$")
  local command = require("tmetric").commands[name == "" and "ui" or name]
  if not command then
    vim.notify("Tmetric: unknown subcommand " .. name, vim.log.levels.ERROR, { title = "tmetric" })
    return
  end
  command(args)
end, {
  nargs = "*",
  desc = "TMetric: ui, start, stop, status",
  complete = function(lead, line)
    -- Only the subcommand completes.
    if line:match("^%s*%S+%s+%S+%s") then
      return {}
    end
    local names = vim.tbl_keys(require("tmetric").commands)
    table.sort(names)
    return vim.tbl_filter(function(name)
      return vim.startswith(name, lead)
    end, names)
  end,
})

for plug, name in pairs({ TmetricUi = "ui", TmetricStart = "start", TmetricStop = "stop", TmetricStatus = "status" }) do
  vim.keymap.set("n", "<Plug>(" .. plug .. ")", function()
    require("tmetric").commands[name]("")
  end, { desc = "TMetric " .. name })
end
