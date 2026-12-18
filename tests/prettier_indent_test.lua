vim.env.PATH = vim.fn.stdpath("data") .. "/mason/bin:" .. vim.env.PATH
assert(vim.fn.executable("prettier") == 1, "Install Prettier via Mason or PATH")
vim.cmd("filetype plugin indent on")
vim.cmd("runtime plugin/editorconfig.lua")
require("options")
require("plugins.formatting")

local tmp = vim.fn.getcwd()
local calls = 0
local system = vim.system
vim.system = function(cmd, ...)
	if cmd[1] == "node" then
		calls = calls + 1
	end
	return system(cmd, ...)
end

local function expect(width, tabs)
	local bo = vim.bo
	local ok = vim.wait(3000, function()
		return bo.shiftwidth == width and bo.tabstop == width and bo.softtabstop == -1
			and bo.expandtab == not tabs
	end)
	assert(ok, ("%s expected %d, tabs=%s, got sw=%d ts=%d sts=%d et=%s"):format(
		vim.api.nvim_buf_get_name(0), width, tostring(tabs), bo.sw, bo.ts, bo.sts, tostring(bo.et)))
end

vim.fn.mkdir("web app/src", "p")
vim.fn.writefile({ "root = true", "[*]", "indent_size = 3", "indent_style = space" }, "web app/.editorconfig")
local config = "web app/.prettierrc"
vim.fn.writefile({
	'{"tabWidth": 4, "overrides": [{"files":"*.ts", "options":{"tabWidth":6,"useTabs":true}}]}',
}, config)
vim.cmd.edit("web app/src/example.ts")
expect(6, true)
local ts = vim.api.nvim_get_current_buf()
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "function f() {", "}" })
vim.cmd("normal! ggoreturn 1;")
assert(vim.fn.getline(2) == "\treturn 1;")
vim.cmd("silent write")
assert(vim.fn.getline(2) == "\treturn 1;")

vim.cmd.edit("web app/src/example.js")
expect(4, false)
local js = vim.api.nvim_get_current_buf()
vim.api.nvim_set_current_buf(ts)
vim.api.nvim_set_current_buf(js)
vim.wait(150)
assert(calls == 2, "Switching buffers should reuse the resolved options")
vim.fn.writefile({ '{"tabWidth": 5}' }, "new-config")
assert(vim.uv.fs_rename("new-config", config))
expect(5, false)
assert(calls == 3, "Shared config changes should defer work for hidden buffers")
vim.api.nvim_set_current_buf(ts)
expect(5, false)
assert(calls == 4)
vim.cmd.edit()
expect(5, false)
vim.fn.delete(config)
expect(3, false)
vim.fn.writefile({ "root = true", "[*]", "indent_size = 4", "indent_style = tab" }, "web app/.editorconfig")
expect(4, true)
vim.fn.writefile({ "root = true", "[*]", "indent_size = 3", "indent_style = space" }, "web app/.editorconfig")
expect(3, false)
vim.fn.writefile({ "module.exports = { tabWidth: 7, useTabs: true }" }, "web app/prettier.config.cjs")
expect(7, true)
vim.fn.writefile({ "module.exports = { tabWidth: 8 }" }, "web app/prettier.config.cjs")
expect(8, false)

vim.fn.writefile({ '{"prettier":{"tabWidth":6,"useTabs":true}}' }, "web app/src/package.json")
expect(6, true)
vim.fn.delete("web app/src/package.json")
expect(8, false)

local notify = vim.notify_once
local warning
vim.notify_once = function(message) warning = message end
vim.fn.writefile({ "module.exports = {" }, "web app/prettier.config.cjs")
assert(vim.wait(3000, function() return warning ~= nil end), "Missing config error")
assert(warning:find("Prettier indent", 1, true))
expect(8, false)
vim.notify_once = notify
vim.fn.writefile({ "module.exports = { tabWidth: 4 }" }, "web app/prettier.config.cjs")
expect(4, false)

vim.cmd.edit("standalone.tsx")
expect(2, false)
vim.cmd("set filetype=text")
vim.wait(250)
assert(vim.bo.shiftwidth == 4 and not vim.bo.expandtab, "Leaked Prettier settings into a text buffer")

-- A local Prettier must win even when Neovim starts outside the project.
vim.fn.mkdir("other/node_modules/.bin", "p")
vim.fn.mkdir("other/node_modules/prettier")
vim.fn.writefile({ "#!/bin/sh" }, "other/node_modules/.bin/prettier")
vim.fn.setfperm("other/node_modules/.bin/prettier", "rwx------")
vim.fn.writefile({
	"exports.resolveConfig = async (file, options) => {",
	"  if (!file.endsWith('local.jsx') || !options.editorconfig) throw Error('Bad arguments');",
	"  return { tabWidth: 9 };",
	"};",
}, "other/node_modules/prettier/index.js")
vim.cmd.edit("other/local.jsx")
expect(9, false)
vim.api.nvim_buf_set_name(0, tmp .. "/web app/renamed.jsx")
expect(4, false)

for _, file in ipairs({ "Component.svelte", "styles.css", "styles.scss", "styles.less", "index.html" }) do
	vim.cmd.edit("web app/src/" .. file)
	expect(4, false)
end
vim.cmd.edit("unrelated.txt")
assert(vim.bo.shiftwidth == 4 and not vim.bo.expandtab)
