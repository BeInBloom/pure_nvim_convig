local root = vim.fn.getcwd()
local suite = root .. "/" .. arg[1]
vim.opt.runtimepath:prepend(root)
vim.opt.runtimepath:append(root .. "/after")
vim.g.mapleader = " "
vim.o.clipboard = ""

vim.o.packlockfile = root .. "/nvim-pack-lock.json"
local lock = vim.json.decode(table.concat(vim.fn.readfile(vim.o.packlockfile), "\n")).plugins
local installed = {}
for _, plugin in ipairs(vim.pack.get(nil, { offline = true, info = true })) do
    installed[plugin.spec.name] = plugin.rev
end
for name, plugin in pairs(lock) do
    assert(installed[name], string.format("Missing installed plugin %q from nvim-pack-lock.json", name))
    assert(
        installed[name] == plugin.rev,
        string.format(
            "Plugin revision mismatch for %q: lockfile has %s, installed %s",
            name,
            plugin.rev,
            installed[name]
        )
    )
end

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
