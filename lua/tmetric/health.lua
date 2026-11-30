local M = {}

function M.check()
  local health, config = vim.health, require("tmetric").config
  health.start("tmetric.nvim")

  if vim.fn.has("nvim-0.11") == 1 then
    health.ok("Neovim " .. tostring(vim.version()))
  else
    health.error("Neovim 0.11 or later is required")
  end

  if vim.fn.executable(config.cmd) == 1 then
    local version = vim.system({ config.cmd, "--version" }, { text = true }):wait()
    health.ok(vim.trim(version.stdout or config.cmd))
  else
    health.error(config.cmd .. " not found", "brew install othercodes/tap/tmetric")
  end

  if pcall(require, "snacks") then
    health.ok("snacks.nvim found")
  else
    health.error("snacks.nvim not found: `:Tmetric ui` needs it", "Install folke/snacks.nvim")
  end
end

return M
