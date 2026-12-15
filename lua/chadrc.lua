-- This file needs to have same structure as nvconfig.lua 
-- https://github.com/NvChad/ui/blob/v3.0/lua/nvconfig.lua
-- Please read that file to know all available options :( 

---@type ChadrcConfig
local M = {}

M.mason = require "configs.mason"

M.base46 = {
	theme = "onedark",

	-- hl_override = {
	-- 	Comment = { italic = true },
	-- 	["@comment"] = { italic = true },
	-- },
}

-- The module reads nothing until nvim-dap has loaded, so Neovim startup is unchanged.
M.ui = {
	statusline = {
		modules = {
			dap = function()
				local debug = package.loaded["configs.dap.debug"]
				return debug and debug.statusline() or ""
			end,
		},
		-- NvChad's default order with the debugger module before diagnostics.
		order = { "mode", "file", "git", "%=", "lsp_msg", "%=", "dap", "diagnostics", "lsp", "cwd", "cursor" },
	},
}

-- M.nvdash = { load_on_startup = true }
-- M.ui = {
--       tabufline = {
--          lazyload = false
--      }
-- }

return M
