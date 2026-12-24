vim.pack.add({
	"https://github.com/mfussenegger/nvim-dap-python",
})

local dap = require("dap")
local dap_python = require("dap-python")
local uv = vim.uv or vim.loop

local python_root_markers = {
	"uv.lock",
	"pyproject.toml",
	"setup.cfg",
	"mypy.ini",
	"pytest.ini",
	"setup.py",
	".venv",
	"venv",
}

local function root(path)
	path = path and path ~= "" and path or vim.api.nvim_buf_get_name(0)
	if path == "" then
		path = uv.cwd()
	end
	return vim.fs.root(path, python_root_markers)
end

local venv_bin = uv.os_uname().sysname:match("Windows") and "Scripts" or "bin"
local python_name = venv_bin == "Scripts" and "python.exe" or "python"

local function venv_python(path)
	return vim.fs.joinpath(path, venv_bin, python_name)
end

local function python_command(project_root)
	project_root = project_root or root() or uv.cwd()

	if uv.fs_stat(vim.fs.joinpath(project_root, "uv.lock")) then
		return { "uv", "run", "python" }
	end

	for _, name in ipairs({ ".venv", "venv" }) do
		local executable = venv_python(vim.fs.joinpath(project_root, name))
		if uv.fs_stat(executable) then
			return { executable }
		end
	end

	local activated = vim.env.VIRTUAL_ENV or vim.env.CONDA_PREFIX
	if activated then
		return { venv_python(activated) }
	end

	local executable = vim.fn.exepath("python3")
	if executable == "" then
		executable = vim.fn.exepath("python")
	end
	return { executable ~= "" and executable or "python" }
end

local function dap_python_command(command, project_root)
	if command[1] ~= "uv" then
		return command
	end
	local probe = vim.list_extend(vim.deepcopy(command), {
		"-c", "import sys; print(sys.executable)",
	})
	local result = vim.system(probe, { cwd = project_root, text = true, timeout = 30000 }):wait()
	local executable = result.code == 0 and vim.trim(result.stdout or "") or ""
	if executable == "" then
		error("Failed to resolve uv Python: " .. vim.trim(result.stderr or "unknown error"))
	end
	return { executable }
end

dap_python.setup(vim.fn.stdpath("data") .. "/mason/bin/debugpy-adapter")

local adapter = dap.adapters.python
dap.adapters.python = function(callback, config)
	local source = type(config.cwd) == "string" and config.cwd or nil
	local project_root = root(source)
	local defaults = { cwd = project_root }
	if config.python == nil and config.pythonPath == nil then
		defaults.python = python_command(project_root)
	end
	local launch_config = vim.tbl_extend("keep", config, defaults)
	adapter(function(resolved_adapter)
		if resolved_adapter.enrich_config then
			local enrich = resolved_adapter.enrich_config
			resolved_adapter.enrich_config = function(actual_config, on_config)
				local enriched = vim.tbl_extend("keep", actual_config, defaults)
				if type(enriched.python) == "table" then
					enriched.python = dap_python_command(enriched.python, enriched.cwd or project_root or uv.cwd())
				end
				enrich(enriched, on_config)
			end
		end
		callback(resolved_adapter)
	end, launch_config)
end
dap.adapters.debugpy = dap.adapters.python

vim.api.nvim_create_autocmd("FileType", {
	group = vim.api.nvim_create_augroup("my_dap_python", { clear = true }),
	pattern = "python",
	callback = function(args)
		vim.keymap.set("n", "<leader>dn", dap_python.test_method, { buffer = args.buf, desc = "Debug nearest test" })
	end,
})

return {
	root = root,
	python_command = python_command,
}
