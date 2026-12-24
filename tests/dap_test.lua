local function map(lhs)
	return vim.fn.maparg(lhs, "n", false, true)
end

local go_debug_calls = 0
local go_setup_calls = 0
package.loaded["dap-go"] = {
	setup = function()
		go_setup_calls = go_setup_calls + 1
	end,
	debug_test = function()
		go_debug_calls = go_debug_calls + 1
	end,
}

local neotest_runs = {}
package.loaded["neotest"] = {
	run = {
		run = function(args)
			table.insert(neotest_runs, args)
		end,
	},
}

require("plugins.dap-go")
assert(go_setup_calls == 1)
vim.cmd.enew()
vim.bo.filetype = "go"
local go_mapping = map("<leader>dn")
assert(go_mapping.buffer == 1 and go_mapping.desc == "Debug nearest test")
go_mapping.callback()
assert(go_debug_calls == 0)
assert(#neotest_runs == 1 and vim.deep_equal(neotest_runs[1], { strategy = "dap" }))

local dap = {
	adapters = {},
	configurations = { python = {} },
	listeners = { before = { event_debugpySockets = {} } },
}
package.loaded["dap"] = dap

local setup_path
local test_method_calls = 0
local dap_python = {
	setup = function(path)
		setup_path = path
		local adapter = function(callback, config)
			callback({
				config = config,
				enrich_config = function(actual_config, on_config)
					on_config(actual_config)
				end,
			})
		end
		dap.adapters.python = adapter
		dap.adapters.debugpy = adapter
	end,
	test_method = function()
		test_method_calls = test_method_calls + 1
	end,
}
package.loaded["dap-python"] = dap_python

local python = require("plugins.dap-python")
assert(setup_path == vim.fn.stdpath("data") .. "/mason/bin/debugpy-adapter")
assert(dap_python.resolve_python == nil)
assert(dap.adapters.debugpy == dap.adapters.python)

local tmp = vim.fn.getcwd()
local function touch(path)
	vim.fn.mkdir(vim.fs.dirname(path), "p")
	vim.fn.writefile({}, path)
end

local function command_for(config)
	local resolved
	dap.adapters.python(function(adapter)
		resolved = adapter.config
	end, config or { request = "launch" })
	return resolved
end

local activated = tmp .. "/activated"
touch(activated .. "/bin/python")
vim.env.VIRTUAL_ENV = activated
vim.env.CONDA_PREFIX = nil

local uv_project = tmp .. "/uv-project"
local uv_file = uv_project .. "/tests/test_example.py"
touch(uv_project .. "/uv.lock")
touch(uv_project .. "/.venv/bin/python")
touch(uv_file)
vim.cmd.edit(uv_file)
assert(python.root(uv_file) == uv_project)
assert(vim.deep_equal(python.python_command(), { "uv", "run", "python" }))
local uv_config = command_for()
assert(vim.deep_equal(uv_config.python, { "uv", "run", "python" }))
assert(uv_config.cwd == uv_project, "uv must run from the current file's project root")
local launch_adapter
dap.adapters.python(function(resolved) launch_adapter = resolved end, { request = "launch" })
local enriched
local original_system = vim.system
vim.system = function(command, opts)
	assert(command[1] == "uv" and opts.cwd == uv_project)
	return {
		wait = function()
			return { code = 0, stdout = uv_project .. "/.venv/bin/python\n" }
		end,
	}
end
launch_adapter.enrich_config({ request = "launch" }, function(config) enriched = config end)
vim.system = original_system
assert(vim.deep_equal(enriched.python, { uv_project .. "/.venv/bin/python" }))
assert(enriched.cwd == uv_project, "enrich_config must preserve the uv project root")

assert(vim.uv.fs_unlink(uv_project .. "/uv.lock"))
assert(vim.deep_equal(python.python_command(uv_project), { uv_project .. "/.venv/bin/python" }))

local venv_project = tmp .. "/venv-project"
touch(venv_project .. "/venv/bin/python")
assert(vim.deep_equal(python.python_command(venv_project), { venv_project .. "/venv/bin/python" }))

local activated_project = tmp .. "/activated-project"
touch(activated_project .. "/pyproject.toml")
assert(vim.deep_equal(python.python_command(activated_project), { activated .. "/bin/python" }))

vim.env.VIRTUAL_ENV = nil
vim.env.CONDA_PREFIX = activated
assert(vim.deep_equal(python.python_command(activated_project), { activated .. "/bin/python" }))
vim.env.CONDA_PREFIX = nil

local system_python = vim.fn.exepath("python3")
if system_python == "" then
	system_python = vim.fn.exepath("python")
end
assert(vim.deep_equal(python.python_command(activated_project), { system_python ~= "" and system_python or "python" }))

local venv_only_file = venv_project .. "/tests/test_venv.py"
touch(venv_only_file)
assert(python.root(venv_only_file) == venv_project)
vim.cmd.edit(uv_file)
local with_cwd = command_for({ request = "launch", cwd = venv_project })
assert(vim.deep_equal(with_cwd.python, { venv_project .. "/venv/bin/python" }))

local explicit_path = command_for({ request = "launch", pythonPath = "/explicit/python" })
assert(explicit_path.pythonPath == "/explicit/python" and explicit_path.python == nil)
local explicit_command = command_for({ request = "launch", python = { "/explicit/python", "-I" } })
assert(vim.deep_equal(explicit_command.python, { "/explicit/python", "-I" }))

vim.cmd.edit(uv_file)
vim.bo.filetype = "python"
local python_mapping = map("<leader>dn")
assert(python_mapping.buffer == 1 and python_mapping.callback == dap_python.test_method)
python_mapping.callback()
assert(test_method_calls == 1)
