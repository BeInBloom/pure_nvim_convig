local install_callback
local setup_opts
local install = {}
function install:await(callback)
	install_callback = callback
end
function install:traceback(err)
	return err
end

package.loaded["nvim-treesitter"] = {
	setup = function(opts)
		setup_opts = opts
	end,
	install = function(languages)
		assert(vim.list_contains(languages, "vue"))
		return install
	end,
}

local modules = {
	"colorscheme",
	"completion",
	"lsp",
	"rust",
	"dap",
	"dap-go",
	"dap-python",
	"neotest",
	"lint",
	"formatting",
	"ui",
	"fzf",
	"noice",
	"which-key",
	"nvim-neo-tree",
	"nvim-autopairs",
	"dashboard",
	"tmux",
	"indent-guides",
	"git",
}
for _, module in ipairs(modules) do
	package.preload["plugins." .. module] = function() end
end
package.preload["plugins.treesitter-textobjects"] = function()
	require("actions.tags").setup()
end

local pack_add = vim.pack.add
local first_add = true
local treesitter_spec
vim.pack.add = function(specs)
	if first_add then
		assert(#vim.api.nvim_get_autocmds({ group = "my_nvim_treesitter_pack", event = "PackChanged" }) == 1)
		treesitter_spec = specs[1]
		first_add = false
	end
	pack_add(specs)
end

local parser_available = false
local language_add = vim.treesitter.language.add
vim.treesitter.language.add = function(lang, ...)
	if not parser_available then
		return nil
	end
	return language_add(lang, ...)
end
local starts = {}
vim.treesitter.start = function(buf, lang)
	starts[#starts + 1] = { buf = buf, lang = lang }
	vim.treesitter.highlighter.active[buf] = {}
end

local packadd = vim.cmd.packadd
local packadds = 0
vim.cmd.packadd = function(...)
	packadds = packadds + 1
	return packadd(...)
end
local updates = 0
vim.cmd.TSUpdate = function()
	updates = updates + 1
end

local buf = vim.api.nvim_get_current_buf()
vim.bo[buf].filetype = "vue"
dofile(vim.api.nvim_get_runtime_file("lua/plugins.lua", false)[1])

assert(treesitter_spec.src == "https://github.com/nvim-treesitter/nvim-treesitter")
assert(treesitter_spec.version == "main")
assert(setup_opts.install_dir == vim.fn.stdpath("data") .. "/site")
assert(type(install_callback) == "function")

vim.api.nvim_exec_autocmds("FileType", { pattern = "vue", modeline = false })
assert(#starts == 0)
assert(#vim.api.nvim_get_autocmds({ group = "my_tag_textobjects", event = "FileType" }) == 1)
assert(vim.fn.maparg("it", "x", false, true).buffer ~= 1, "parser must be unavailable before installation")

parser_available = true
install_callback(nil, true)

assert(#starts == 1 and starts[1].buf == buf and starts[1].lang == "vue")
for _, mode in ipairs({ "x", "o" }) do
	for _, lhs in ipairs({ "it", "at" }) do
		assert(vim.fn.maparg(lhs, mode, false, true).buffer == 1, mode .. " " .. lhs)
	end
end
vim.api.nvim_exec_autocmds("FileType", { pattern = "vue", modeline = false })
assert(#starts == 1)

local function pack_changed(name, kind, active)
	local old_packadds, old_updates = packadds, updates
	vim.api.nvim_exec_autocmds("PackChanged", {
		group = "my_nvim_treesitter_pack",
		data = { spec = { name = name }, kind = kind, active = active },
	})
	return packadds - old_packadds, updates - old_updates
end

local added, updated = pack_changed("nvim-treesitter", "install", false)
assert(added == 1 and updated == 1)
added, updated = pack_changed("nvim-treesitter", "update", true)
assert(added == 0 and updated == 1)
added, updated = pack_changed("nvim-treesitter", "delete", false)
assert(added == 0 and updated == 0)
added, updated = pack_changed("other-plugin", "install", false)
assert(added == 0 and updated == 0)
