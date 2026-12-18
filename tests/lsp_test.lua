package.loaded["fzf-lua"] = { lsp_document_symbols = vim.schedule, lsp_workspace_symbols = vim.schedule }
require("lsp_attach")

-- In-process RPC keeps Neovim's real LspAttach/LspDetach and capability checks.
local function attach(name, capabilities)
	local id = assert(vim.lsp.start({
		name = name,
		cmd = function(dispatchers)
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
		end,
	}))
	assert(vim.wait(1000, function() return #vim.lsp.get_clients({ bufnr = 0, id = id }) == 1 end))
	return id
end

local function map(lhs)
	return vim.fn.maparg(lhs, "n", false, true)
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
for _, id in ipairs({ rust, second }) do
	vim.lsp.get_client_by_id(id):stop(true)
end
