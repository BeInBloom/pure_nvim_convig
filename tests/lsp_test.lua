package.loaded["fzf-lua"] = { lsp_document_symbols = vim.schedule, lsp_workspace_symbols = vim.schedule }
vim.cmd.packadd("nvim-lspconfig")

local function rpc(capabilities, server)
	return function(dispatchers)
		server.request = dispatchers.server_request
		local closed = false
		return {
			request = function(method, _, respond)
				vim.schedule(function()
					respond(nil, method == "initialize" and { capabilities = capabilities } or nil, 1)
				end)
				return true, 1
			end,
			notify = function() return true end,
			is_closing = function() return closed end,
			terminate = function()
				closed = true
				dispatchers.on_exit(0, 0)
			end,
		}
	end
end

local lua_ls = vim.lsp.config.lua_ls
assert(lua_ls.root_dir == nil)
assert(vim.deep_equal(lua_ls.root_markers, {
	{ ".emmyrc.json", ".luarc.json", ".luarc.jsonc" },
	{ ".luacheckrc", ".stylua.toml", "stylua.toml", "selene.toml", "selene.yml" },
	{ ".git" },
}))
assert(lua_ls.cmd[1] == "lua-language-server" and vim.deep_equal(lua_ls.filetypes, { "lua" }))
assert(lua_ls.settings.Lua.codeLens.enable and lua_ls.settings.Lua.hint.enable)

local zls = vim.lsp.config.zls
assert(zls.cmd[1] == "zls" and vim.deep_equal(zls.filetypes, { "zig", "zir" }))
assert(vim.deep_equal(zls.root_markers, { "zls.json", "build.zig", ".git" }))
assert(zls.settings.zls.enable_build_on_save)
assert(vim.deep_equal(zls.settings.zls.build_on_save_args, { "check", "-fincremental" }))

local function settings_for(root)
	local client = {
		config = { settings = vim.deepcopy(lua_ls.settings) },
		workspace_folders = root and { { name = root, uri = vim.uri.from_fname(root) } } or nil,
	}
	lua_ls.on_init(client, { capabilities = {} })
	return client.config.settings.Lua
end

local tmp = vim.fn.getcwd()
local unrelated = settings_for(tmp .. "/unrelated")
assert(unrelated.runtime == nil and unrelated.diagnostics.globals == nil)
assert(unrelated.workspace.library == nil and unrelated.workspace.checkThirdParty == false)

local configured_root = tmp .. "/configured"
vim.fn.mkdir(configured_root, "p")
vim.fn.writefile({ "{}" }, configured_root .. "/.luarc.json")
local configured = settings_for(configured_root)
assert(configured.runtime == nil and configured.diagnostics.globals == nil and configured.workspace.library == nil)

local nvim_settings = settings_for(vim.fn.stdpath("config"))
assert(nvim_settings.runtime.version == "LuaJIT")
assert(vim.deep_equal(nvim_settings.runtime.path, { "lua/?.lua", "lua/?/init.lua" }))
assert(vim.deep_equal(nvim_settings.diagnostics.globals, { "vim" }))
assert(vim.deep_equal(nvim_settings.workspace.library, { vim.env.VIMRUNTIME }))
assert(nvim_settings.completion.enable and nvim_settings.workspace.checkThirdParty == false)
assert(lua_ls.settings.Lua.runtime == nil and lua_ls.settings.Lua.diagnostics.globals == nil)

local function root_client(bufnr)
	local config = vim.deepcopy(lua_ls)
	config.name = "lua_ls-root-test"
	config.cmd = rpc({}, {})
	local id = assert(vim.lsp.start(config, {
		bufnr = bufnr,
		_root_markers = config.root_markers,
		reuse_client = function() return false end,
	}))
	local client = assert(vim.lsp.get_client_by_id(id))
	assert(vim.wait(1000, function() return client.initialized end))
	return id, client
end

local function close_root_client(bufnr, id)
	vim.lsp.buf_detach_client(bufnr, id)
	vim.lsp.get_client_by_id(id):stop(true)
	vim.api.nvim_buf_delete(bufnr, { force = true })
end

local standalone_path = tmp .. "/standalone.lua"
vim.fn.writefile({}, standalone_path)
local named = vim.api.nvim_create_buf(true, false)
vim.api.nvim_buf_set_name(named, standalone_path)
local named_id, named_client = root_client(named)
assert(named_client.root_dir == nil and named_client.workspace_folders == nil)
close_root_client(named, named_id)

local unnamed = vim.api.nvim_create_buf(true, false)
local unnamed_id, unnamed_client = root_client(unnamed)
assert(unnamed_client.root_dir == nil and unnamed_client.workspace_folders == nil)
close_root_client(unnamed, unnamed_id)

local project = tmp .. "/project"
vim.fn.mkdir(project .. "/.git", "p")
vim.fn.writefile({}, project .. "/init.lua")
local project_buf = vim.api.nvim_create_buf(true, false)
vim.api.nvim_buf_set_name(project_buf, project .. "/init.lua")
local project_id, project_client = root_client(project_buf)
assert(project_client.root_dir == project)
assert(project_client.workspace_folders[1].name == project)
close_root_client(project_buf, project_id)

local register_calls = 0
local unregister_calls = 0
local original_register = vim.lsp.handlers["client/registerCapability"]
local original_unregister = vim.lsp.handlers["client/unregisterCapability"]
vim.lsp.handlers["client/registerCapability"] = function(...)
	register_calls = register_calls + 1
	return original_register(...)
end
vim.lsp.handlers["client/unregisterCapability"] = function(...)
	unregister_calls = unregister_calls + 1
	return original_unregister(...)
end
require("lsp_attach")

-- In-process RPC keeps Neovim's real LspAttach/LspDetach and capability checks.
local function attach(name, capabilities, client_capabilities)
	local server = {}
	local id = assert(vim.lsp.start({
		name = name,
		cmd = rpc(capabilities, server),
		capabilities = client_capabilities,
	}))
	assert(vim.wait(1000, function() return #vim.lsp.get_clients({ bufnr = 0, id = id }) == 1 end))
	return id, server
end

local function map(lhs)
	return vim.fn.maparg(lhs, "n", false, true)
end

local function buffer_map_count(lhs)
	local count = 0
	for _, mapping in ipairs(vim.api.nvim_buf_get_keymap(0, "n")) do
		if mapping.lhs == lhs then
			count = count + 1
		end
	end
	return count
end

local rust = attach("rust-analyzer", {
	hoverProvider = true, definitionProvider = true, inlayHintProvider = true, codeActionProvider = true,
})
local rust_action = map("<leader>la").callback
assert(map("K").desc == "Hover actions" and map("<leader>dn").buffer == 1)
assert(map("<leader>lh").buffer == 1)
local second = attach("second", {
	hoverProvider = true, definitionProvider = true, referencesProvider = true, codeActionProvider = true,
})
assert(map("K").desc == "Hover actions" and map("<leader>la").callback == rust_action)
assert(map("gr").nowait == 1)
vim.lsp.buf_detach_client(0, rust)
assert(vim.wait(500, function() return map("<leader>lh").buffer ~= 1 end))
assert(map("<leader>dn").buffer ~= 1 and map("<leader>la").callback ~= rust_action)
assert(map("K").desc == "Hover" and map("gd").buffer == 1 and map("gr").nowait == 1)

local custom = function() end
vim.keymap.set("n", "gd", custom, { buffer = 0 })
vim.lsp.buf_detach_client(0, second)
assert(vim.wait(500, function() return map("gr").buffer ~= 1 end))
assert(map("gd").callback == custom and map("K").buffer ~= 1 and map("<leader>la").buffer ~= 1)
vim.keymap.del("n", "gd", { buffer = 0 })

local dynamic, server = attach("dynamic", { hoverProvider = true }, {
	textDocument = { references = { dynamicRegistration = true } },
})
local client = assert(vim.lsp.get_client_by_id(dynamic))
assert(map("gr").buffer ~= 1 and not client:supports_method("textDocument/references", 0))
local registration = { id = "references", method = "textDocument/references" }
assert(server.request("client/registerCapability", { registrations = { registration } }) == vim.NIL)
assert(register_calls == 1 and client:supports_method("textDocument/references", 0))
assert(map("gr").buffer == 1 and buffer_map_count("gr") == 1)
local references_callback = map("gr").callback
assert(server.request("client/registerCapability", { registrations = { registration } }) == vim.NIL)
assert(register_calls == 2 and map("gr").callback == references_callback and buffer_map_count("gr") == 1)
assert(server.request("client/unregisterCapability", {
	unregisterations = { { id = registration.id, method = registration.method } },
}) == vim.NIL)
assert(unregister_calls == 1 and not client:supports_method("textDocument/references", 0))
assert(map("gr").buffer ~= 1 and buffer_map_count("gr") == 0 and map("K").buffer == 1)

for _, id in ipairs({ rust, second, dynamic }) do
	local attached_client = vim.lsp.get_client_by_id(id)
	if attached_client then
		attached_client:stop(true)
	end
end
