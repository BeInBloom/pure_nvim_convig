vim.pack.add({
	"https://github.com/nvim-lua/plenary.nvim",
	"https://github.com/nvim-neotest/nvim-nio",
	{ src = "https://github.com/nvim-neotest/neotest", version = vim.version.range("^5") },
	{ src = "https://github.com/fredrikaverpil/neotest-golang", version = vim.version.range("^2") },
	"https://github.com/nvim-neotest/neotest-python",
})

local neotest = require("neotest")
local python = require("plugins.dap-python")
local uv = vim.uv or vim.loop

local python_root
local function python_runner(command)
	if command[1] ~= "uv" then
		return require("neotest-python.base").get_runner(command)
	end
	local project_root = python_root or python.root() or uv.cwd()
	local probe = vim.list_extend(vim.deepcopy(command), {
		"-c",
		"import importlib.util; print('pytest' if importlib.util.find_spec('pytest') else 'django' if importlib.util.find_spec('django') else 'unittest')",
	})
	local future = require("nio").control.future()
	local ok = pcall(vim.system, probe, { cwd = project_root, text = true, timeout = 30000 }, function(result)
		future.set(result)
	end)
	if not ok then
		return "unittest"
	end
	local result = future.wait()
	local runner = result.code == 0 and vim.trim(result.stdout or "") or ""
	if runner == "pytest" or runner == "django" then
		return runner
	end
	return "unittest"
end

local python_adapter = require("neotest-python")({
	python = function(root)
		return python.python_command(python_root or root)
	end,
	runner = python_runner,
})
python_adapter.root = python.root

local function at_python_root(path, callback)
	local previous = python_root
	python_root = python.root(path) or uv.cwd()
	local ok, result = pcall(callback)
	python_root = previous
	if not ok then
		error(result, 0)
	end
	return result
end

local discover_positions = python_adapter.discover_positions
python_adapter.discover_positions = function(path)
	return at_python_root(path, function()
		return discover_positions(path)
	end)
end

local build_spec = python_adapter.build_spec
python_adapter.build_spec = function(args)
	local path = args.tree:data().path
	local root = python.root(path) or uv.cwd()
	local spec = at_python_root(path, function()
		return build_spec(args)
	end)
	if spec then
		spec.cwd = root
		if spec.strategy then
			spec.strategy.cwd = root
		end
	end
	return spec
end

neotest.setup({
	adapters = {
		require("neotest-golang")(),
		python_adapter,
		require("rustaceanvim.neotest"),
	},
})

local function run_file()
	neotest.run.run(vim.fn.expand("%"))
end

local run_all_markers = { "go.work", "go.mod", "pyproject.toml", "pytest.ini", "setup.py", "Cargo.toml" }
local function run_all()
	local path = vim.api.nvim_buf_get_name(0)
	local root
	if path:sub(-3) == ".go" then
		root = vim.fs.root(path, "go.work")
	end
	if path ~= "" then
		root = root or vim.fs.root(path, run_all_markers)
	end
	neotest.run.run(root or uv.cwd())
end

local function stop()
	local last_position = neotest.run.get_last_run()
	neotest.run.stop(last_position and { last_position } or { interactive = true })
end

local function open_output()
	neotest.output.open({ enter = true, auto_close = true })
end

vim.keymap.set("n", "<leader>tr", neotest.run.run, { desc = "Run nearest test" })
vim.keymap.set("n", "<leader>tt", run_file, { desc = "Run file tests" })
vim.keymap.set("n", "<leader>tT", run_all, { desc = "Run all tests" })
vim.keymap.set("n", "<leader>tl", neotest.run.run_last, { desc = "Run last test" })
vim.keymap.set("n", "<leader>tS", stop, { desc = "Stop tests" })
vim.keymap.set("n", "<leader>ts", neotest.summary.toggle, { desc = "Toggle test summary" })
vim.keymap.set("n", "<leader>to", open_output, { desc = "Test output" })
vim.keymap.set("n", "<leader>tO", neotest.output_panel.toggle, { desc = "Toggle test output panel" })
