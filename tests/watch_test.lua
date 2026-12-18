vim.o.autoread = true
require("actions.file_watch").setup()

local function expect_line(value)
	assert(vim.wait(1500, function() return vim.api.nvim_get_current_line() == value end),
		"Expected " .. value .. ", got " .. vim.api.nvim_get_current_line())
end

vim.fn.writefile({ "before" }, "target.txt")
assert(vim.uv.fs_utime("target.txt", 1, 1))
vim.cmd.edit("target.txt")
vim.fn.writefile({ "after external write" }, "target.txt")
expect_line("after external write")

-- Keep replacement timestamps distinct even on filesystems with coarse clocks.
local mtime = 10
local function replace(line)
	vim.fn.writefile({ line }, "new.txt")
	mtime = mtime + 10
	assert(vim.uv.fs_utime("new.txt", mtime, mtime))
	assert(vim.uv.fs_rename("new.txt", "target.txt"))
end

replace("atomic")
expect_line("atomic")
vim.bo.undolevels = vim.bo.undolevels
vim.cmd("normal! A local")
replace("updated on disk")
assert(vim.wait(1000, function() return vim.b.pending_external_check end))
assert(vim.bo.modified and vim.api.nvim_get_current_line() == "atomic local")
vim.cmd("silent undo")
assert(not vim.bo.modified, "Undo did not return to a clean buffer")
-- In -l mode there is no normal-mode input loop to emit TextChanged.
vim.cmd("doautocmd TextChanged")
expect_line("updated on disk")
assert(not vim.bo.modified)

vim.cmd("bwipeout")
assert(vim.uv.fs_symlink(vim.fn.getcwd() .. "/target.txt", "link.txt"))
vim.cmd.edit("link.txt")
replace("changed through symlink")
expect_line("changed through symlink")
vim.bo.undolevels = vim.bo.undolevels
vim.cmd("normal! A edits")
replace("another version")
assert(vim.wait(1000, function() return vim.b.pending_external_check end))
vim.cmd("silent undo")
assert(not vim.bo.modified, "Undo did not return to a clean buffer")
vim.cmd("doautocmd TextChanged")
vim.bo.undolevels = vim.bo.undolevels
vim.cmd("normal! A newer")
vim.wait(100)
assert(vim.bo.modified and vim.api.nvim_get_current_line() == "changed through symlink newer")
vim.cmd("silent undo")
assert(not vim.bo.modified, "Undo did not return to a clean buffer")
vim.cmd("doautocmd TextChanged")
expect_line("another version")
assert(not vim.b.pending_external_check)
vim.bo.undolevels = vim.bo.undolevels
vim.cmd("normal! A saved")
vim.cmd("doautocmd FocusGained")
assert(vim.b.pending_external_check)
vim.cmd("silent write")
assert(not vim.b.pending_external_check)
