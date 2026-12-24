local fzf = require("fzf-lua")

vim.diagnostic.config({
	virtual_text = true,
})

local lsp_augroup = vim.api.nvim_create_augroup("my_lsp_config", { clear = true })
local external_format_clients = {
	biome = true,
	cssls = true,
	eslint = true,
	html = true,
	ts_ls = true,
}

local function apply_client_overrides(client)
	if client.name == "ruff" then
		client.server_capabilities.hoverProvider = false
	end

	if external_format_clients[client.name] then
		client.server_capabilities.documentFormattingProvider = false
		client.server_capabilities.documentRangeFormattingProvider = false
	end
end

local function toggle_inlay_hints()
	local opts = { bufnr = vim.api.nvim_get_current_buf() }
	vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled(opts), opts)
end

local rust = require("actions.rust")
local generic = {
	gd = { vim.lsp.buf.definition, "Goto definition", "textDocument/definition" },
	gr = { vim.lsp.buf.references, "References", "textDocument/references" },
	gi = { vim.lsp.buf.implementation, "Implementation", "textDocument/implementation" },
	K = { function() vim.lsp.buf.hover() end, "Hover", "textDocument/hover" },
	["<leader>la"] = { vim.lsp.buf.code_action, "Code action", "textDocument/codeAction" },
	["<leader>lr"] = { vim.lsp.buf.rename, "Rename", "textDocument/rename" },
	["<leader>ls"] = { fzf.lsp_document_symbols, "Document symbols", "textDocument/documentSymbol" },
	["<leader>lS"] = { fzf.lsp_workspace_symbols, "Workspace symbols", "workspace/symbol" },
	["<leader>lh"] = { toggle_inlay_hints, "Toggle inlay hints", "textDocument/inlayHint" },
}

local all_keys = vim.tbl_keys(vim.tbl_extend("force", generic, rust))

local function matches(current, mapping)
	return mapping and current.callback == mapping[1] and current.desc == mapping[2]
end

local function refresh_maps(bufnr, detaching_id)
	local wanted = {}
	local has_rust = false
	for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
		-- LspDetach fires before the departing client leaves get_clients().
		if client.id ~= detaching_id then
			has_rust = has_rust or client.name == "rust-analyzer"
			for lhs, mapping in pairs(generic) do
				if client:supports_method(mapping[3], bufnr) then
					wanted[lhs] = mapping
				end
			end
		end
	end
	if has_rust then
		wanted = vim.tbl_extend("force", wanted, rust)
	end

	vim.api.nvim_buf_call(bufnr, function()
		for _, lhs in ipairs(all_keys) do
			local current = vim.fn.maparg(lhs, "n", false, true)
			local ours = current.buffer == 1 and (matches(current, generic[lhs]) or matches(current, rust[lhs]))
			local builtin_hover = lhs == "K" and current.desc == "vim.lsp.buf.hover()"
			local mapping = wanted[lhs]
			if not mapping and ours then
				vim.keymap.del("n", lhs, { buffer = bufnr })
			elseif mapping and not matches(current, mapping) and (ours or current.buffer ~= 1 or builtin_hover) then
				-- nowait keeps gr responsive despite Neovim's longer gr* mappings.
				vim.keymap.set("n", lhs, mapping[1], { buffer = bufnr, desc = mapping[2], nowait = true })
			end
		end
	end)
end

local function refresh_client_maps(client_id)
	local client = vim.lsp.get_client_by_id(client_id)
	if not client then
		return
	end
	for bufnr in pairs(client.attached_buffers) do
		if vim.api.nvim_buf_is_valid(bufnr) then
			refresh_maps(bufnr)
		end
	end
end

for _, method in ipairs({ "client/registerCapability", "client/unregisterCapability" }) do
	local original = vim.lsp.handlers[method]
	vim.lsp.handlers[method] = function(err, params, ctx, config)
		local result = original(err, params, ctx, config)
		refresh_client_maps(ctx.client_id)
		return result
	end
end

vim.api.nvim_create_autocmd({ "LspAttach", "LspDetach" }, {
	group = lsp_augroup,
	callback = function(args)
		local id = args.data.client_id
		if args.event == "LspAttach" then
			local client = vim.lsp.get_client_by_id(id)
			if client then
				apply_client_overrides(client)
			end
		end
		refresh_maps(args.buf, args.event == "LspDetach" and id or nil)
	end,
})
