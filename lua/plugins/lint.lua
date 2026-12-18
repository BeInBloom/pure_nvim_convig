vim.pack.add({
	"https://github.com/mfussenegger/nvim-lint",
})

local lint = require("lint")

lint.linters_by_ft = {
	go = { "golangcilint" },
}

-- Loading the bundled linter synchronously runs golangci-lint and go env.
local go_linter
local function prepare_go_linter()
	for _, tool in ipairs({ "go", "golangci-lint" }) do
		if vim.fn.executable(tool) == 0 then
			return false, "Missing executable: " .. tool
		end
	end
	if not go_linter then
		local linter = lint.linters.golangcilint
		if not linter or not linter.args then
			return false, "Failed to initialize golangci-lint"
		end
		-- go env GOMOD describes Neovim's cwd. Resolve the target per buffer.
		linter.args[#linter.args] = function()
			local filename = vim.api.nvim_buf_get_name(0)
			return vim.fs.root(filename, "go.mod") and vim.fs.dirname(filename) or filename
		end
		go_linter = linter
	end
	return true
end

local function lint_buffer(args)
	local bufnr = args and args.buf or vim.api.nvim_get_current_buf()
	if vim.bo[bufnr].filetype ~= "go" then
		return
	end

	local filename = vim.api.nvim_buf_get_name(bufnr)
	if filename == "" then
		return
	end
	local ok, message = prepare_go_linter()
	if not ok then
		if not args then
			vim.notify(message, vim.log.levels.WARN)
		end
		return
	end

	-- With :wall the saved buffer may be hidden. nvim-lint uses buffer 0.
	vim.api.nvim_buf_call(bufnr, function()
		lint.try_lint(nil, { cwd = vim.fs.dirname(filename) })
	end)
end

vim.api.nvim_create_autocmd("BufWritePost", {
	group = vim.api.nvim_create_augroup("my_lint", { clear = true }),
	callback = lint_buffer,
})

vim.keymap.set("n", "<leader>ll", lint_buffer, {
	desc = "Lint buffer",
})
