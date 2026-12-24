local uv = vim.uv
local tmp = vim.fn.getcwd()
local runs = {}
local stops = {}
local last_position
local setup_config

local neotest = {
	run = {
		run = function(args)
			table.insert(runs, args)
		end,
		run_last = function() end,
		stop = function(args)
			table.insert(stops, args)
		end,
		get_last_run = function()
			return last_position
		end,
	},
	setup = function(config)
		setup_config = config
	end,
	summary = { toggle = function() end },
	output = { open = function() end },
	output_panel = { toggle = function() end },
}
package.loaded["neotest"] = neotest
package.loaded["neotest-golang"] = function()
	return { name = "go" }
end
package.loaded["rustaceanvim.neotest"] = { name = "rust" }

local python_roots = {
	"uv.lock",
	"pyproject.toml",
	"setup.cfg",
	"mypy.ini",
	"pytest.ini",
	"setup.py",
	".venv",
	"venv",
}
local resolver_calls = 0
local python = {
	root = function(path)
		return vim.fs.root(path, python_roots)
	end,
	python_command = function(root)
		resolver_calls = resolver_calls + 1
		if uv.fs_stat(vim.fs.joinpath(root, "uv.lock")) then
			return { "uv", "run", "python" }
		end
		return { "python", root }
	end,
}
package.loaded["plugins.dap-python"] = python

local adapter_config
local detect_runner = false
local python_adapter = {}
package.loaded["neotest-python"] = setmetatable({}, {
	__call = function(_, config)
		adapter_config = config
		return python_adapter
	end,
})

python_adapter.discover_positions = function()
	return adapter_config.python(uv.cwd())
end
python_adapter.build_spec = function()
	local command = adapter_config.python(uv.cwd())
	return {
		command = command,
		runner = detect_runner and adapter_config.runner(command) or nil,
		strategy = { name = "debug", cwd = uv.cwd() },
	}
end

require("plugins.neotest")
assert(setup_config and setup_config.adapters[1].name == "go")
assert(setup_config.adapters[2] == python_adapter and setup_config.adapters[3].name == "rust")
assert(python_adapter.root == python.root)
assert(type(adapter_config.runner) == "function", "uv runner detection must be root-aware")

local uv_project = tmp .. "/uv-only"
local uv_file = uv_project .. "/tests/test_root.py"
vim.fn.mkdir(uv_project .. "/tests", "p")
vim.fn.writefile({}, uv_project .. "/uv.lock")
vim.fn.writefile({}, uv_file)
assert(vim.deep_equal(python_adapter.discover_positions(uv_file), { "uv", "run", "python" }))
assert(resolver_calls == 1, "Python discovery invoked the resolver more than once")

local args = {
	tree = {
		data = function()
			return { path = uv_file }
		end,
	},
}
local spec = python_adapter.build_spec(args)
assert(vim.deep_equal(spec.command, { "uv", "run", "python" }))
assert(spec.cwd == uv_project and spec.strategy.cwd == uv_project)
assert(resolver_calls == 2, "Building a run spec invoked the resolver more than once")

detect_runner = true
local original_system = vim.system
vim.system = function(command, opts, callback)
	assert(command[1] == "uv" and opts.cwd == uv_project)
	vim.schedule(function()
		callback({ code = 0, stdout = "pytest\n" })
	end)
end
local async_spec
local finished = false
require("nio").run(function()
	async_spec = python_adapter.build_spec(args)
	finished = true
end)
assert(vim.wait(1000, function() return finished end), "Async uv runner detection did not finish")
vim.system = original_system
detect_runner = false
assert(async_spec.runner == "pytest", "uv runner detection did not select pytest from the project root")

local function map(lhs)
	return vim.fn.maparg(lhs, "n", false, true)
end

local function edit_project_file(name, marker, relative)
	local project = tmp .. "/" .. name
	local file = project .. "/" .. relative
	vim.fn.mkdir(vim.fs.dirname(file), "p")
	vim.fn.writefile({}, project .. "/" .. marker)
	vim.fn.writefile({}, file)
	vim.cmd.edit(file)
	map("<leader>tT").callback()
	assert(runs[#runs] == project, ("Expected %s root for %s, got %s"):format(project, marker, tostring(runs[#runs])))
	return project, file
end

edit_project_file("go-module", "go.mod", "pkg/module_test.go")
edit_project_file("python-pyproject", "pyproject.toml", "tests/test_project.py")
edit_project_file("python-pytest", "pytest.ini", "tests/test_project.py")
edit_project_file("python-setup", "setup.py", "tests/test_project.py")
edit_project_file("rust-project", "Cargo.toml", "src/lib.rs")

local workspace = tmp .. "/go-workspace"
local workspace_file = workspace .. "/module/pkg/workspace_test.go"
vim.fn.mkdir(workspace .. "/module/pkg", "p")
vim.fn.writefile({}, workspace .. "/go.work")
vim.fn.writefile({}, workspace .. "/module/go.mod")
vim.fn.writefile({}, workspace_file)
vim.cmd.edit(workspace_file)
map("<leader>tT").callback()
assert(runs[#runs] == workspace, "run_all must prefer go.work over the nested go.mod")

vim.cmd.enew()
map("<leader>tT").callback()
assert(runs[#runs] == tmp, "An unnamed buffer must fall back to cwd")

last_position = nil
map("<leader>tS").callback()
assert(vim.deep_equal(stops[#stops], { interactive = true }))
last_position = "project::last-test"
map("<leader>tS").callback()
assert(vim.deep_equal(stops[#stops], { "project::last-test" }))
