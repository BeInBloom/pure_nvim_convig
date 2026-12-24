vim.o.autoread = true
require("nvim.autoread").enable()
local file_watch = require("actions.file_watch")
file_watch.setup()

local autocmd_count = #vim.api.nvim_get_autocmds({ group = "ExternalFileReload" })
file_watch.setup()
assert(#vim.api.nvim_get_autocmds({ group = "ExternalFileReload" }) == autocmd_count,
	"setup() created duplicate autocommands")

local function expect_line(value)
	assert(vim.wait(2000, function() return vim.api.nvim_get_current_line() == value end),
		"Expected " .. value .. ", got " .. vim.api.nvim_get_current_line())
end

local function expect_conflict()
	assert(vim.wait(2000, function() return vim.b.pending_external_check end),
		"FileChangedShell conflict was not recorded")
end

local function undo_and_reload()
	vim.cmd("silent undo")
	assert(not vim.bo.modified, "Undo did not return to a clean buffer")
	-- In -l mode there is no normal-mode input loop to emit TextChanged.
	vim.cmd("doautocmd TextChanged")
end

vim.fn.writefile({ "before" }, "target.txt")
assert(vim.uv.fs_utime("target.txt", 1, 1))
vim.cmd.edit("target.txt")
vim.fn.writefile({ "after external write" }, "target.txt")
assert(vim.uv.fs_utime("target.txt", 10, 10))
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
expect_conflict()
-- Let nvim.autoread finish its 100 ms debounce and update b_mtime.
vim.wait(250)
assert(vim.bo.modified and vim.api.nvim_get_current_line() == "atomic local")
vim.cmd("checktime")
assert(vim.bo.modified and vim.api.nvim_get_current_line() == "atomic local")
undo_and_reload()
expect_line("updated on disk")
assert(not vim.bo.modified)
assert(not vim.b.pending_external_check)

vim.bo.undolevels = vim.bo.undolevels
vim.cmd("normal! A protected")
replace("external while modified")
expect_conflict()
vim.wait(250)
assert(vim.bo.modified, "External replacement reloaded a modified buffer")
assert(vim.api.nvim_get_current_line() == "updated on disk protected")
undo_and_reload()
expect_line("external while modified")

vim.cmd("bwipeout")
assert(vim.uv.fs_symlink(vim.fn.getcwd() .. "/target.txt", "link.txt"))
vim.cmd.edit("link.txt")
replace("changed through symlink")
expect_line("changed through symlink")
vim.bo.undolevels = vim.bo.undolevels
vim.cmd("normal! A edits")
replace("another version")
expect_conflict()
vim.wait(250)
assert(vim.bo.modified and vim.api.nvim_get_current_line() == "changed through symlink edits")
undo_and_reload()
expect_line("another version")
assert(not vim.b.pending_external_check)

assert(vim.uv.fs_unlink("target.txt"))
vim.wait(300)
assert(vim.api.nvim_get_current_line() == "another version")
assert(not vim.bo.modified)
replace("recreated")
expect_line("recreated")

vim.bo.undolevels = vim.bo.undolevels
vim.cmd("normal! A local")
assert(vim.uv.fs_unlink("target.txt"))
vim.wait(300)
assert(vim.bo.modified and vim.api.nvim_get_current_line() == "recreated local")
replace("after delete and recreate")
expect_conflict()
vim.wait(250)
assert(vim.bo.modified and vim.api.nvim_get_current_line() == "recreated local")
undo_and_reload()
expect_line("after delete and recreate")
assert(not vim.bo.modified)
