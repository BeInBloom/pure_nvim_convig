-- Must be set before the plugin is loaded.
vim.g.rustaceanvim = {
	server = {
		-- No check override: rustaceanvim defaults to clippy with --no-deps.
		default_settings = {
			["rust-analyzer"] = {
				inlayHints = {
					typeHints = { enable = true },
					parameterHints = { enable = true },
					chainingHints = { enable = true },
				},
			},
		},
	},
}

vim.pack.add({
	{ src = "https://github.com/mrcjkb/rustaceanvim", version = vim.version.range("^9") },
})
