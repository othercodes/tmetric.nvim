rockspec_format = "3.0"
package = "tmetric.nvim"
version = "scm-1"
source = {
  url = "git+https://github.com/othercodes/tmetric.nvim",
}
description = {
  summary = "Open the TMetric TUI and start or stop timers from Neovim",
  homepage = "https://github.com/othercodes/tmetric.nvim",
  license = "MIT",
}
test_dependencies = {
  "nlua",
}
build = {
  type = "builtin",
  copy_directories = { "doc", "plugin" },
}
