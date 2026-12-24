vim.cmd.packadd("nvim-lspconfig")
vim.env.PATH = vim.fn.stdpath("data") .. "/mason/bin:" .. vim.env.PATH
assert(vim.fn.executable("svelteserver") == 1, "Install svelte-language-server via Mason")
-- Keep the real packages on the runtimepath, but use an isolated Mason formatter directory.
vim.env.XDG_DATA_HOME = vim.fn.getcwd() .. "/data"
package.loaded["fzf-lua"] = { lsp_document_symbols = vim.schedule, lsp_workspace_symbols = vim.schedule }
require("lsp_attach")
require("plugins.formatting")

local project = vim.fn.getcwd() .. "/project"
vim.fn.mkdir(project .. "/src", "p")
vim.fn.writefile({}, project .. "/bun.lock")
vim.fn.writefile({}, project .. "/src/Existing.svelte")
local function root_for(name)
	local result
	vim.lsp.config.svelte.root_dir(vim.fn.bufadd(name), function(root) result = root end)
	return result
end
assert(root_for("project/src/Existing.svelte") == project)
assert(root_for("project/src/New.svelte") == project)
assert(root_for("untitled://Test.svelte") == nil)

assert(root_for("/nvim-test-standalone/New.svelte") == "/nvim-test-standalone")

local svelte_config = vim.lsp.config.svelte
local function mock_client(id, root)
	return {
		id = id,
		root_dir = root,
		stopped = false,
		notifications = {},
		is_stopped = function(self)
			return self.stopped
		end,
		notify = function(self, method, params)
			table.insert(self.notifications, { method = method, params = params })
		end,
		exec_cmd = function(self, command)
			self.migration = command
		end,
	}
end

local function write_typescript(path)
	vim.fn.writefile({ "const value = 1;" }, path)
	vim.cmd.edit(vim.fn.fnameescape(path))
	vim.cmd("silent write")
end

local other = vim.fn.getcwd() .. "/other"
vim.fn.mkdir(other .. "/src", "p")
vim.fn.mkdir(other .. "/.git", "p")
local first = mock_client(9101, project)
local second = mock_client(9102, other)
local component = vim.fn.bufadd(project .. "/src/Watcher.svelte")
local second_component = vim.fn.bufadd(project .. "/src/WatcherTwo.svelte")
local other_component = vim.fn.bufadd(other .. "/src/Watcher.svelte")
svelte_config.on_attach(first, component)
svelte_config.on_attach(first, second_component)
svelte_config.on_attach(second, other_component)

local first_ts = project .. "/src/watcher.ts"
local second_ts = other .. "/src/watcher.ts"
write_typescript(first_ts)
assert(#first.notifications == 1, "Repeated attach must install only one watcher per client")
assert(first.notifications[1].method == "$/onDidChangeTsOrJsFile")
assert(first.notifications[1].params.uri == vim.uri_from_fname(first_ts))
assert(#second.notifications == 0, "Svelte watcher notified a client from another root")
write_typescript(second_ts)
assert(#first.notifications == 1)
assert(#second.notifications == 1)

first.stopped = true
write_typescript(first_ts)
assert(#first.notifications == 1, "Stopped Svelte client received a notification")
first.stopped = false
svelte_config.on_exit(0, 0, first.id)
write_typescript(first_ts)
assert(#first.notifications == 1, "Svelte watcher survived client exit")
svelte_config.on_exit(0, 0, second.id)
write_typescript(second_ts)
assert(#second.notifications == 1, "Second Svelte watcher survived client exit")

vim.api.nvim_buf_call(component, function()
	vim.cmd("LspMigrateToSvelte5")
end)
assert(first.migration and first.migration.command == "migrate_to_svelte_5")
assert(first.migration.arguments[1] == vim.uri_from_bufnr(component))

vim.fn.mkdir("loose/.git", "p")
vim.lsp.enable("svelte")
vim.cmd.edit("loose/New.svelte")
vim.bo.filetype = "svelte"
local function server()
	return vim.lsp.get_clients({ bufnr = 0, name = "svelte", method = "textDocument/formatting" })[1]
end
assert(vim.wait(6000, server), "No Svelte formatter before first write")
assert(server().root_dir == vim.fn.getcwd() .. "/loose", vim.inspect({ server().root_dir, vim.fn.getcwd(), vim.api.nvim_buf_get_name(0) }))
local count = 0
vim.api.nvim_create_autocmd("LspRequest", {
	callback = function(ev)
		local req = ev.data.request
		if req.method == "textDocument/formatting" and req.type == "pending" then
			count = count + 1
		end
	end,
})
vim.api.nvim_set_current_line("<h1>{  x }</h1>")
vim.cmd("silent write")
assert(vim.api.nvim_get_current_line() == "<h1>{x}</h1>", vim.api.nvim_get_current_line())
assert(count == 1, "Expected exactly one LSP format request, got " .. count)

local function install(cmd, modules, label)
	vim.fn.mkdir(vim.fs.dirname(cmd), "p")
	vim.fn.mkdir(modules .. "/prettier-plugin-svelte", "p")
	local plugin = modules .. "/prettier-plugin-svelte/plugin.js"
	vim.fn.writefile({}, plugin)
	vim.fn.writefile({
		"#!/bin/sh",
		'[ "$1" = --plugin ] && [ "$2" = "' .. plugin .. '" ] || exit 1',
		"cat >/dev/null",
		"echo " .. label,
	}, cmd)
	assert(vim.fn.setfperm(cmd, "rwx------") == 1)
	return plugin
end

local mason = vim.fn.stdpath("data") .. "/mason"
install(mason .. "/bin/prettier", mason .. "/packages/prettier/node_modules", "mason")
vim.cmd("silent write")
assert(vim.api.nvim_get_current_line() == "mason")
local modules = vim.fn.getcwd() .. "/node_modules"
local plugin = install(modules .. "/.bin/prettier", modules, "local")
vim.cmd("silent write")
assert(vim.api.nvim_get_current_line() == "local")
vim.fn.writefile({ "#!/bin/sh", "echo syntax-error >&2", "exit 1" }, modules .. "/.bin/prettier")
local failure
require("conform").format({ quiet = true }, function(err) failure = err end)
assert(failure and count == 1, "Prettier errors must not trigger the fallback")
vim.fn.delete(plugin)
vim.cmd("silent write")
assert(vim.api.nvim_get_current_line() == "mason")
assert(count == 1, "Unexpected double formatting")
vim.bo.ft = "javascript"
local config = require("conform").get_formatter_config("prettier", 0)
assert(config.args(config, { buf = 0, filename = "sample.js" })[1] == "--stdin-filepath")
assert(vim.wait(1000, function() return vim.fn.maparg("gd", "n", false, true).buffer ~= 1 end))
