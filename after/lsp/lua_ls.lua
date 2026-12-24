local nvim_config = vim.fs.normalize(vim.fn.stdpath("config"))

return {
	on_init = function(client)
		local folder = client.workspace_folders and client.workspace_folders[1]
		if not folder or vim.fs.normalize(folder.name) ~= nvim_config then
			return
		end
		if vim.uv.fs_stat(folder.name .. "/.luarc.json") or vim.uv.fs_stat(folder.name .. "/.luarc.jsonc") then
			return
		end

		client.config.settings.Lua = vim.tbl_deep_extend("force", client.config.settings.Lua, {
			runtime = {
				version = "LuaJIT",
				path = { "lua/?.lua", "lua/?/init.lua" },
			},
			diagnostics = {
				globals = { "vim" },
			},
			workspace = {
				library = { vim.env.VIMRUNTIME },
			},
		})
	end,
	settings = {
		Lua = {
			completion = {
				enable = true,
			},
			diagnostics = {
				enable = true,
			},
			workspace = {
				checkThirdParty = false,
			},
		},
	},
}
