require("autocmd")
local original = vim.deprecate
vim.deprecate = function(name, ...)
	assert(name ~= "vim.hl.on_yank", "Deprecated yank handler")
	return original(name, ...)
end
vim.api.nvim_set_current_line("hello")
vim.cmd.normal({ "yy", bang = true })
local function highlights()
	return vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, {})
end
assert(#highlights() > 0, "No highlight on yank")
assert(vim.wait(1000, function() return #highlights() == 0 end), "Highlight did not expire")
