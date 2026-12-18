local ag = vim.api.nvim_create_augroup

local highlight_group = ag("YankHighlight", { clear = true })
local highlight = vim.hl.hl_op or vim.hl.on_yank

vim.api.nvim_create_autocmd("TextYankPost", {
	callback = function()
		highlight({ timeout = 170 })
	end,
	group = highlight_group,
})

require("actions.file_watch").setup()
