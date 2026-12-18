local markers = {
	{ "package-lock.json", "yarn.lock", "pnpm-lock.yaml", "bun.lockb", "bun.lock", "deno.lock" },
	".git",
}

return {
	root_dir = function(bufnr, on_dir)
		-- A named file buffer has a file URI even before the first write.
		local filename = vim.api.nvim_buf_get_name(bufnr)
		if filename ~= "" and vim.startswith(vim.uri_from_bufnr(bufnr), "file://") then
			on_dir(vim.fs.root(bufnr, markers) or vim.fs.dirname(filename))
		end
	end,
}
