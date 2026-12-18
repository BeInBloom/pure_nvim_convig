local tmp = vim.fn.getcwd()
local log = tmp .. "/calls"
vim.env.PATH = tmp
local function tool(name, lines)
	vim.fn.writefile(lines, name)
	assert(vim.fn.setfperm(name, "rwx------") == 1)
end

tool("go", { "#!/bin/sh", "echo go >> " .. log, "echo /dev/null" })
tool("golangci-lint", {
	"#!/bin/sh",
	'if [ "$1" = version ]; then echo version >> ' .. log .. "; echo 'version 2.5.0'; exit; fi",
	"for last do :; done",
	'echo "$PWD:$last" >> ' .. log,
	"echo '{}'",
})

require("plugins.lint")
vim.bo.ft = "text"
vim.cmd("silent write sample.txt")
assert(vim.fn.filereadable(log) == 0, "Go tools invoked before the first Go check")

vim.fn.mkdir("pkg/sub", "p")
vim.fn.writefile({}, "pkg/go.mod")
vim.fn.mkdir("standalone")
for _, file in ipairs({ "pkg/sub/main.go", "standalone/main.go" }) do
	vim.cmd.edit(file)
	vim.bo.ft = "go"
	vim.api.nvim_set_current_line("package main")
end
vim.cmd("enew")
vim.cmd("silent wall")
assert(vim.wait(2000, function() return #require("lint").get_running() == 0 end))
local calls = vim.fn.readfile(log)
local pkg, standalone = tmp .. "/pkg/sub", tmp .. "/standalone"
local expected = { "version", "go", pkg .. ":" .. pkg, standalone .. ":" .. standalone .. "/main.go" }
assert(vim.deep_equal(vim.fn.sort(calls), vim.fn.sort(expected)), vim.inspect(calls))

vim.cmd.edit("standalone/main.go")
vim.bo.ft = "go"
local warnings = {}
vim.notify = function(message) table.insert(warnings, message) end
for _, name in ipairs({ "go", "golangci-lint" }) do
	vim.fn.setfperm(name, "rw-------")
	vim.cmd("silent write")
	assert(#warnings == 0)
	vim.fn.maparg(" ll", "n", false, true).callback()
	assert(#warnings == 1 and warnings[1]:find(name, 1, true))
	warnings = {}
	vim.fn.setfperm(name, "rwx------")
end
