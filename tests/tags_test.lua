vim.cmd.packadd("nvim-treesitter")
require("plugins.treesitter-textobjects")

local function edit(text, keys, expected)
	local cursor = assert(text:find("|", 1, true))
	local lines = vim.split(text:gsub("|", ""), "\n")
	vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
	vim.api.nvim_win_set_cursor(0, { 1, cursor - 1 })
	vim.cmd.normal({ keys })
	local actual = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
	assert(actual == expected, ("%s %s %s => %q, expected %q"):format(vim.bo.ft, keys, text, actual, expected))
end

for _, ft in ipairs({ "html", "svelte", "vue", "heex", "javascript", "javascriptreact", "typescriptreact" }) do
	vim.bo.ft = ft
	assert(vim.fn.maparg("it", "o", false, true).buffer == 1, ft)
	edit("<div>|</div><span>abc</span>", "dit", "<div></div><span>abc</span>")
	edit("<div><b>|</b><span>abc</span></div>", "cit", "<div><b></b><span>abc</span></div>")
	edit("<div>|   </div><span>abc</span>", "dit", "<div></div><span>abc</span>")
	edit("<div><b>|Привет</b></div>", "citx", "<div><b>x</b></div>")
	edit("<div><|input /></div>", "dit", "<div><input /></div>")
	edit("<div><|input /></div>", "dat", "<div></div>")
	edit("<div><b>|hi</b></div>", "yat", "<div><b>hi</b></div>")
	assert(vim.fn.getreg('"') == "<b>hi</b>")
	edit("<d|iv>\n  <b>текст</b>\n</div>", "dit", "<div></div>")
	edit("<div>|a<b>b</b>c</div>", "vitd", "<div></div>")
end

vim.bo.ft = "vue"
edit("<template> | <div>text</div></template><script>let x = 1</script>", "dit", "<template></template><script>let x = 1</script>")
edit("<tem|plate><div>text</div></template><script>let x = 1</script>", "dat", "<script>let x = 1</script>")
edit("<template></template><script>|let x = 1</script>", "dit", "<template></template><script></script>")
edit("<template></template><script>|let x = 1</script><style></style>", "dat", "<template></template><style></style>")
edit("<template></template><style>|.a { color: red; }</style>", "dit", "<template></template><style></style>")
edit("<template></template><style>|.a { color: red; }</style>", "dat", "<template></template>")
edit("<template>|</template><script></script><style></style>", "dit", "<template></template><script></script><style></style>")
edit("<tem|plate /><script></script><style></style>", "dit", "<template /><script></script><style></style>")
edit("<tem|plate /><script></script><style></style>", "dat", "<script></script><style></style>")
edit("<template><section><div>|text</div></section></template>", "dit", "<template><section><div></div></section></template>")
edit("<template><section><div>|text</div></section></template>", "dat", "<template><section></section></template>")
edit("<template><section><div><b>|text</b></div></section></template>", "dit", "<template><section><div><b></b></div></section></template>")

vim.bo.ft = "html"
edit("<div></div>| <span>abc</span>", "dat", "<div></div> <span>abc</span>")
edit("<script>|let x = 1</script>", "dit", "<script></script>")
vim.o.selection = "exclusive"
edit("<div>|Привет</div>", "dit", "<div></div>")

vim.bo.ft = "text"
for _, mode in ipairs({ "x", "o" }) do
	assert(vim.fn.maparg("it", mode) == "" and vim.fn.maparg("at", mode) == "")
end
