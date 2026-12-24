vim.cmd.packadd("nvim-lspconfig")
vim.cmd.packadd("nvim-treesitter")
assert(vim.fn.executable("gleam") == 1, "Install gleam")
assert(vim.treesitter.language.add("gleam"), "Install the Gleam Tree-sitter parser")

package.loaded["fzf-lua"] = { lsp_document_symbols = vim.schedule, lsp_workspace_symbols = vim.schedule }
require("lsp_attach")
require("plugins.formatting")

local project = vim.fn.getcwd() .. "/project"
vim.fn.mkdir(project .. "/src", "p")
vim.fn.writefile({
	'name = "gleam_nvim_test"',
	'version = "1.0.0"',
	'target = "javascript"',
}, project .. "/gleam.toml")
local source = project .. "/src/main.gleam"
vim.fn.writefile({ "pub fn main() -> Int {", '\t"not an Int"', "}" }, source)

vim.lsp.enable("gleam")
vim.cmd.edit(source)
vim.bo.filetype = "gleam"
vim.treesitter.start(0)
local parser = assert(vim.treesitter.get_parser(0, "gleam"))
assert(parser:parse()[1]:root():type() == "source_file")
assert(vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()])

local function server()
	return vim.lsp.get_clients({ bufnr = 0, name = "gleam" })[1]
end
assert(vim.wait(10000, function()
	return server() and server():supports_method("textDocument/formatting", 0)
end), "No Gleam language server")
assert(server().root_dir == project, vim.inspect({ server().root_dir, project }))
assert(vim.fn.maparg("gd", "n", false, true).buffer == 1)
assert(vim.fn.maparg("K", "n", false, true).buffer == 1)
assert(vim.wait(10000, function() return #vim.diagnostic.get(0) > 0 end), "No Gleam diagnostics")

local format_requests = 0
vim.api.nvim_create_autocmd("LspRequest", {
	callback = function(args)
		local request = args.data.request
		if request.method == "textDocument/formatting" and request.type == "pending" then
			format_requests = format_requests + 1
		end
	end,
})
vim.api.nvim_buf_set_lines(0, 0, -1, false, {
	"pub fn add(a:Int,b:Int)->Int{",
	"a+b",
	"}",
})
vim.cmd("silent write")
assert(vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), {
	"pub fn add(a: Int, b: Int) -> Int {",
	"  a + b",
	"}",
}))
assert(format_requests == 1, "Expected one Gleam LSP format request, got " .. format_requests)
