vim.env.PATH = vim.fn.stdpath("data") .. "/mason/bin:" .. vim.env.PATH
assert(vim.fn.executable("prettier") == 1, "Install Prettier via Mason or PATH")
vim.cmd("filetype plugin indent on")
vim.cmd("runtime plugin/editorconfig.lua")
require("options")
local fs_event_callbacks = {}
local new_fs_event = vim.uv.new_fs_event
vim.uv.new_fs_event = function()
	local handle = new_fs_event()
	if not handle then
		return nil
	end
	return {
		start = function(_, dir, flags, callback)
			fs_event_callbacks[dir] = callback
			return handle:start(dir, flags, callback)
		end,
		close = function() handle:close() end,
	}
end
require("plugins.formatting")

local tmp = vim.fn.getcwd()
local calls = 0
local system = vim.system
local function counted_system(cmd, ...)
	if cmd[1] == "node" then
		calls = calls + 1
	end
	return system(cmd, ...)
end
vim.system = counted_system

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
vim.cmd("doautocmd FileType typescript")
vim.cmd("doautocmd FileType typescript")
local _, undo_count = vim.b[ts].undo_ftplugin:gsub("setlocal et< sw< ts< sts<", "")
assert(undo_count == 1, "undo_ftplugin should contain the Prettier cleanup once")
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
local directory_event = assert(fs_event_callbacks[tmp .. "/web app"])
directory_event(nil, nil)
assert(vim.wait(3000, function() return calls == 3 end), "name=nil should refresh directory users")
vim.fn.writefile({ '{"tabWidth": 5}' }, "new-config")
assert(vim.uv.fs_rename("new-config", config))
expect(5, false)
assert(calls == 4, "Shared config changes should defer work for hidden buffers")
vim.api.nvim_set_current_buf(ts)
expect(5, false)
assert(calls == 5)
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
local imported = "web app/prettier-indent-import.cjs"
vim.fn.writefile({ "module.exports = { tabWidth: 10 }" }, imported)
vim.fn.writefile({ 'module.exports = require("./prettier-indent-import.cjs")' }, "web app/prettier.config.cjs")
expect(10, false)
vim.fn.writefile({ "module.exports = { tabWidth: 11 }" }, imported)
vim.wait(150)
assert(vim.bo.shiftwidth == 10, "An imported config should wait for manual refresh")
vim.cmd("PrettierIndentRefresh")
expect(11, false)
vim.fn.writefile({ "module.exports = { tabWidth: 12 }" }, imported)
vim.cmd("PrettierIndentRefresh!")
expect(12, false)
vim.api.nvim_set_current_buf(js)
expect(12, false)
vim.api.nvim_set_current_buf(ts)

local malformed_notify = vim.notify_once
local malformed_warning
vim.notify_once = function(message) malformed_warning = message end
vim.system = function(_, _, callback)
	calls = calls + 1
	callback({ code = 0, stdout = "not-json\n", stderr = "" })
	return {}
end
vim.cmd("PrettierIndentRefresh")
assert(vim.wait(3000, function() return malformed_warning ~= nil end), "Missing malformed stdout error")
assert(malformed_warning:find("Prettier indent", 1, true))
vim.system = counted_system
vim.notify_once = malformed_notify
expect(12, false)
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
vim.fn.mkdir("vanish", "p")
vim.fn.writefile({ '{"tabWidth":6}' }, "vanish/.prettierrc")
vim.cmd.edit("vanish/example.js")
expect(6, false)
local vanished = vim.api.nvim_get_current_buf()
local conform = require("conform")
local get_formatter_info = conform.get_formatter_info
conform.get_formatter_info = function(name, buf)
	local info = get_formatter_info(name, buf)
	if buf == vanished then
		info.cwd = tmp .. "/vanish"
	end
	return info
end
local vanished_notify = vim.notify_once
local vanished_warning
vim.notify_once = function(message) vanished_warning = message end
assert(vim.fn.delete("vanish", "rf") == 0)
vim.cmd("PrettierIndentRefresh")
assert(vim.wait(3000, function() return vanished_warning ~= nil end), "Missing disappeared cwd error")
assert(vanished_warning:find("Prettier indent", 1, true))
conform.get_formatter_info = get_formatter_info
vim.notify_once = vanished_notify
vim.cmd.edit("unrelated.txt")
assert(vim.bo.shiftwidth == 4 and not vim.bo.expandtab)
