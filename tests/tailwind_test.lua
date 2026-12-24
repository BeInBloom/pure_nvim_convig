vim.cmd.packadd("nvim-lspconfig")

package.loaded["blink.cmp"] = {
	get_lsp_capabilities = function()
		return {}
	end,
}
package.loaded["mason"] = { setup = function() end }
package.loaded["mason-lspconfig"] = { setup = function() end }
local pack_add = vim.pack.add
vim.pack.add = function() end
local config_root = vim.fs.dirname(vim.fs.dirname(debug.getinfo(1, "S").source:sub(2)))
dofile(config_root .. "/lua/plugins/lsp.lua")
vim.pack.add = pack_add

local config = vim.lsp.config.tailwindcss
for _, filetype in ipairs({ "elixir", "eelixir", "heex", "html-eex" }) do
	assert(vim.tbl_contains(config.filetypes, filetype), "Missing Tailwind filetype: " .. filetype)
end

local cwd = vim.fn.getcwd()
local function make_project(name, files)
	local root = cwd .. "/" .. name
	vim.fn.mkdir(root, "p")
	for path, lines in pairs(files) do
		local filename = root .. "/" .. path
		vim.fn.mkdir(vim.fs.dirname(filename), "p")
		vim.fn.writefile(lines, filename)
	end
	return root
end

local function root_for(path)
	local bufnr = vim.fn.bufadd(path)
	local called = false
	local result
	config.root_dir(bufnr, function(root)
		called = true
		result = root
	end)
	return result, called
end

local function assert_no_root(path)
	local root, called = root_for(path)
	assert(root == nil and not called, "Unexpected Tailwind root for " .. path .. ": " .. vim.inspect(root))
end

local plain = make_project("plain", {
	[".git/HEAD"] = {},
	["src/index.html"] = {},
	["src/index.heex"] = {},
})
assert_no_root(plain .. "/src/index.html")
assert_no_root(plain .. "/src/index.heex")

local configured = make_project("configured", {
	[".git/HEAD"] = {},
	["tailwind.config.ts"] = { "export default {};" },
	["src/index.heex"] = {},
})
assert(root_for(configured .. "/src/index.heex") == configured)

local dependency = make_project("dependency", {
	["package.json"] = { '{"devDependencies":{"tailwindcss":"^4.0.0"}}' },
	["src/index.html"] = {},
})
assert(root_for(dependency .. "/src/index.html") == dependency)

local postcss = make_project("postcss-only", {
	[".git/HEAD"] = {},
	["package.json"] = { '{"devDependencies":{"autoprefixer":"latest"}}' },
	["postcss.config.js"] = { "module.exports = {};" },
	["src/index.html"] = {},
})
assert_no_root(postcss .. "/src/index.html")

local elixir = make_project("elixir-tailwind", {
	["mix.lock"] = { '"tailwind": {:hex, :tailwind, "0.3.1"},' },
	["lib/example_web.ex"] = {},
	["lib/example_web/index.heex"] = {},
})
assert(root_for(elixir .. "/lib/example_web.ex") == elixir)
assert(root_for(elixir .. "/lib/example_web/index.heex") == elixir)

local plain_elixir = make_project("elixir-plain", {
	[".git/HEAD"] = {},
	["mix.lock"] = { '"phoenix": {:hex, :phoenix, "1.8.0"},' },
	["lib/example_web/index.heex"] = {},
})
assert_no_root(plain_elixir .. "/lib/example_web/index.heex")

local v4 = make_project("tailwind-v4", {
	[".git/HEAD"] = {},
	["src/app.css"] = { "@import 'tailwindcss';" },
	["src/index.html"] = {},
})
assert(root_for(v4 .. "/src/index.html") == v4)

local v4_buffer = make_project("tailwind-v4-buffer", {
	[".git/HEAD"] = {},
})
local css = vim.fn.bufadd(v4_buffer .. "/styles/entry.css")
vim.fn.bufload(css)
vim.api.nvim_buf_set_lines(css, 0, -1, false, { '@import "tailwindcss";' })
local called = false
config.root_dir(css, function(root)
	called = true
	assert(root == v4_buffer)
end)
assert(called, "Unsaved CSS entrypoint did not enable Tailwind")

local plain_css = make_project("plain-css", {
	[".git/HEAD"] = {},
	["src/app.css"] = { '@import "another-library";' },
	["src/index.html"] = {},
})
assert_no_root(plain_css .. "/src/index.html")
