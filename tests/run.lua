local root = vim.fn.getcwd()
local suite = root .. "/" .. arg[1]
vim.opt.runtimepath:prepend(root)
vim.opt.runtimepath:append(root .. "/after")
vim.g.mapleader = " "
vim.o.clipboard = ""

-- Load only installed packages. Tests must never install plugins or update the lockfile.
vim.pack.add = function(specs)
	for _, spec in ipairs(specs) do
		local src = type(spec) == "string" and spec or spec.src
		vim.cmd.packadd({ vim.fs.basename(src), bang = true })
	end
end

local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp, "p")
vim.cmd.cd(tmp)
dofile(suite)
assert(vim.v.errmsg == "", vim.v.errmsg)
