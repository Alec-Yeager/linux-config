vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

require("config.lazy")
require("config.keybinds")
require("config.editor")
require("config.lsp")
local exists, pkg = pcall(require, "local")
if exists then
	pkg.setup()
end
