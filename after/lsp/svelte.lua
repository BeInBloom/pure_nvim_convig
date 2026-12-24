local uri_from_buf = vim.uri and vim.uri.from_buf or vim.uri_from_bufnr
local markers = {
	{ "package-lock.json", "yarn.lock", "pnpm-lock.yaml", "bun.lockb", "bun.lock", "deno.lock" },
	".git",
}

local function buffer_root(bufnr)
	-- A named file buffer has a file URI even before the first write.
	local filename = vim.api.nvim_buf_get_name(bufnr)
	if filename ~= "" and vim.startswith(uri_from_buf(bufnr), "file://") then
		return vim.fs.root(bufnr, markers) or vim.fs.dirname(filename)
	end
end

return {
	root_dir = function(bufnr, on_dir)
		local root = buffer_root(bufnr)
		if root then
			on_dir(root)
		end
	end,
	on_attach = function(client, bufnr)
		-- Workaround to trigger reloading JS/TS files.
		-- See https://github.com/sveltejs/language-tools/issues/2008
		local group = vim.api.nvim_create_augroup("lspconfig.svelte." .. client.id, {})
		vim.api.nvim_create_autocmd("BufWritePost", {
			pattern = { "*.js", "*.ts" },
			group = group,
			callback = function(ctx)
				if client:is_stopped() then
					return
				end
				local root = buffer_root(ctx.buf)
				if root and client.root_dir and vim.fs.normalize(root) == vim.fs.normalize(client.root_dir) then
					client:notify("$/onDidChangeTsOrJsFile", { uri = uri_from_buf(ctx.buf) })
				end
			end,
		})
		vim.api.nvim_buf_create_user_command(bufnr, "LspMigrateToSvelte5", function()
			client:exec_cmd({
				title = "Migrate Component to Svelte 5 Syntax",
				command = "migrate_to_svelte_5",
				arguments = { uri_from_buf(bufnr) },
			})
		end, { desc = "Migrate Component to Svelte 5 Syntax" })
	end,
	on_exit = function(_, _, client_id)
		pcall(vim.api.nvim_del_augroup_by_name, "lspconfig.svelte." .. client_id)
	end,
}
