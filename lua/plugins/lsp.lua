vim.pack.add({
	"https://github.com/mason-org/mason.nvim",
	"https://github.com/mason-org/mason-lspconfig.nvim",
	"https://github.com/neovim/nvim-lspconfig",
})

vim.lsp.config("*", {
	capabilities = require("blink.cmp").get_lsp_capabilities(),
})

-- Preserve ts_ls's Deno exclusions and replace only its standalone cwd fallback.
local ts_root_dir = vim.lsp.config.ts_ls.root_dir
vim.lsp.config("ts_ls", {
	root_dir = function(bufnr, on_dir)
		ts_root_dir(bufnr, function(root)
			local markers = {
				"package-lock.json", "yarn.lock", "pnpm-lock.yaml", "bun.lockb", "bun.lock", "deno.lock", ".git",
			}
			if root == vim.fn.getcwd() and not vim.fs.root(bufnr, markers) then
				root = vim.fs.dirname(vim.api.nvim_buf_get_name(bufnr))
			end
			on_dir(root)
		end)
	end,
})

-- Tailwind's '.git' fallback is too broad for polyglot repositories. Keep all
-- upstream filetypes, but require evidence of Tailwind at the selected root.
local tailwind_root_dir = vim.lsp.config.tailwindcss.root_dir
local tailwind_config_files = {
	"tailwind.config.js",
	"tailwind.config.cjs",
	"tailwind.config.mjs",
	"tailwind.config.ts",
	"theme/static_src/tailwind.config.js",
	"theme/static_src/tailwind.config.cjs",
	"theme/static_src/tailwind.config.mjs",
	"theme/static_src/tailwind.config.ts",
}
local tailwind_css_files = {
	"app.css",
	"src/app.css",
	"src/index.css",
	"src/main.css",
	"src/styles.css",
	"assets/css/app.css",
	"static/css/app.css",
}

local function read_lines(path, max_lines)
	local stat = vim.uv.fs_stat(path)
	if not stat or stat.type ~= "file" or stat.size > 2 * 1024 * 1024 then
		return
	end
	local ok, lines = pcall(vim.fn.readfile, path, "", max_lines)
	if ok then
		return lines
	end
end

local function package_has_tailwind(path)
	local lines = read_lines(path, 4096)
	if not lines then
		return false
	end
	local ok, package = pcall(vim.json.decode, table.concat(lines, "\n"))
	if not ok or type(package) ~= "table" then
		return false
	end
	for _, field in ipairs({ "dependencies", "devDependencies", "peerDependencies", "optionalDependencies" }) do
		local dependencies = package[field]
		if type(dependencies) == "table" and dependencies.tailwindcss ~= nil then
			return true
		end
	end
	return false
end

local function mix_lock_has_tailwind(path)
	for _, line in ipairs(read_lines(path, 8192) or {}) do
		if line:match('["\']tailwind["\']%s*:') then
			return true
		end
	end
	return false
end

local function css_has_tailwind(lines)
	return table.concat(lines, "\n"):match('@import%s+["\']tailwindcss["\']') ~= nil
end

local function has_tailwind(root, bufnr)
	for _, name in ipairs(tailwind_config_files) do
		if vim.uv.fs_stat(vim.fs.joinpath(root, name)) then
			return true
		end
	end
	if package_has_tailwind(vim.fs.joinpath(root, "package.json"))
		or mix_lock_has_tailwind(vim.fs.joinpath(root, "mix.lock")) then
		return true
	end

	local filename = vim.api.nvim_buf_get_name(bufnr)
	if filename:match("%.css$") and css_has_tailwind(vim.api.nvim_buf_get_lines(bufnr, 0, 512, false)) then
		return true
	end
	for _, name in ipairs(tailwind_css_files) do
		local lines = read_lines(vim.fs.joinpath(root, name), 512)
		if lines and css_has_tailwind(lines) then
			return true
		end
	end
	return false
end

vim.lsp.config("tailwindcss", {
	root_dir = function(bufnr, on_dir)
		tailwind_root_dir(bufnr, function(root)
			if root and has_tailwind(root, bufnr) then
				on_dir(root)
			end
		end)
	end,
})

require("mason").setup({
	PATH = "prepend",
	max_concurrent_installers = 4,
	ui = {
		check_outdated_packages_on_open = true,
		border = "rounded",
		width = 0.8,
		height = 0.9,
		backdrop = 60,
		icons = {
			package_installed = "✓",
			package_pending = "➜",
			package_uninstalled = "✗",
		},
	},
})

require("mason-lspconfig").setup({
	ensure_installed = {
		"lua_ls",
		"gopls",
		"zls",
		"elixirls",
		"clojure_lsp",
		"ruff",
		"pyrefly",
		"html",
		"cssls",
		"tailwindcss",
		"ts_ls",
		"svelte",
		"eslint",
	},
	-- rust-analyzer is run by rustaceanvim (lua/plugins/rust.lua).
	automatic_enable = { exclude = { "rust_analyzer" } },
})

vim.lsp.enable("gleam")
