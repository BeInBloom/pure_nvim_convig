local function rust_lsp(...)
	local args = { ... }
	return function()
		vim.cmd.RustLsp(args)
	end
end

return {
	["K"] = { rust_lsp("hover", "actions"), "Hover actions" },
	["<leader>la"] = { rust_lsp("codeAction"), "Code action" },
	["<leader>le"] = { rust_lsp("explainError", "current"), "Explain error" },
	["<leader>lE"] = { rust_lsp("renderDiagnostic", "current"), "Render diagnostic" },
	["<leader>rr"] = { function() vim.cmd.RustLsp({ "runnables", bang = true }) end, "Rerun last runnable" },
	["<leader>rR"] = { rust_lsp("runnables"), "Runnables" },
	["<leader>rt"] = { rust_lsp("testables"), "Testables" },
	["<leader>rm"] = { rust_lsp("expandMacro"), "Expand macro" },
	["<leader>rc"] = { rust_lsp("openCargo"), "Open Cargo.toml" },
	["<leader>rd"] = { rust_lsp("openDocs"), "Open docs.rs" },
	["<leader>rp"] = { rust_lsp("parentModule"), "Parent module" },
	["<leader>dn"] = { rust_lsp("debug"), "Debug at cursor" },
}
