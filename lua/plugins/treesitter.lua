vim.pack.add({
	{ src = "https://github.com/nvim-treesitter/nvim-treesitter", version = "main" },
})

local ts = require("nvim-treesitter")

ts.setup({
	install_dir = vim.fn.stdpath("data") .. "/site",
})

local filetypes = {
	"lua",
	"vim",
	"markdown",
	"python",
	"rust",
	"zig",
	"gleam",
	"elixir",
	"clojure",
	"go",
	"sh",
	"bash",
	"html",
	"css",
	"javascript",
	"javascriptreact",
	"typescript",
	"typescriptreact",
	"vue",
	"heex",
	"svelte",
}

local enabled_filetypes = {}
for _, filetype in ipairs(filetypes) do
	enabled_filetypes[filetype] = true
end

local function start(buf)
	if not vim.api.nvim_buf_is_valid(buf) or not vim.api.nvim_buf_is_loaded(buf) then
		return
	end
	local filetype = vim.bo[buf].filetype
	if not enabled_filetypes[filetype] or vim.treesitter.highlighter.active[buf] then
		return
	end
	local lang = vim.treesitter.language.get_lang(filetype)
	if lang and vim.treesitter.language.add(lang) then
		vim.treesitter.start(buf, lang)
	end
end

vim.api.nvim_create_autocmd("FileType", {
	group = vim.api.nvim_create_augroup("my_treesitter", { clear = true }),
	pattern = filetypes,
	callback = function(args)
		start(args.buf)
	end,
})

local tag_group = vim.api.nvim_create_augroup("my_tag_textobjects", { clear = false })
local install = ts.install({
	"vim",
	"regex",
	"lua",
	"bash",
	"markdown",
	"markdown_inline",
	"go",
	"rust",
	"zig",
	"gleam",
	"elixir",
	"clojure",
	"python",
	"html",
	"css",
	"javascript",
	"typescript",
	"tsx",
	"vue",
	"heex",
	"svelte",
})

install:await(function(err)
	if err then
		error(install:traceback(err), 0)
	end
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		start(buf)
		if vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_is_loaded(buf)
			and enabled_filetypes[vim.bo[buf].filetype] then
			vim.api.nvim_buf_call(buf, function()
				vim.api.nvim_exec_autocmds("FileType", {
					group = tag_group,
					pattern = vim.bo[buf].filetype,
					modeline = false,
				})
			end)
		end
	end
end)
