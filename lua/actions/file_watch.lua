local M = {}

local watcher
local pending = {}
local reload_scheduled = {}

local function set_pending(bufnr, value)
	pending[bufnr] = value or nil
	if vim.api.nvim_buf_is_valid(bufnr) then
		vim.b[bufnr].pending_external_check = value or nil
	end
end

local function report_error(action, bufnr, err)
	if tostring(err):find("E211:", 1, true) then
		return
	end
	vim.api.nvim_echo({
		{ ("file_watch: %s failed for buffer %d: %s"):format(action, bufnr, err) },
	}, true, { err = true })
end

local function check_file(bufnr)
	if not vim.api.nvim_buf_is_loaded(bufnr) or vim.bo[bufnr].buftype ~= ""
		or vim.api.nvim_buf_get_name(bufnr) == "" then
		return
	end
	local ok, err = pcall(vim.cmd.checktime, bufnr)
	if not ok then
		report_error("checktime", bufnr, err)
	end
end

local function check_current_file()
	check_file(vim.api.nvim_get_current_buf())
end

local function stop_watching()
	if watcher then
		watcher.handle:stop()
		watcher.handle:close()
		watcher = nil
	end
end

local function watch_current_file()
	local bufnr = vim.api.nvim_get_current_buf()
	local name = vim.api.nvim_buf_get_name(bufnr)
	local path = name ~= "" and vim.fn.fnamemodify(name, ":p") or nil
	if watcher and watcher.bufnr == bufnr and watcher.path == path then
		return
	end

	stop_watching()
	if not path or vim.bo[bufnr].buftype ~= "" then
		return
	end

	-- nvim.autoread stops watching a missing file. Keep a directory watch so
	-- atomic replacements and later recreation still trigger a check.
	local real_path = vim.uv.fs_realpath(path) or path
	local basename = vim.fs.basename(real_path)
	local handle = vim.uv.new_fs_event()
	if not handle then
		return
	end
	local state = { bufnr = bufnr, path = path, handle = handle }
	local ok = handle:start(vim.fs.dirname(real_path), {}, function(err, filename)
		if err or (filename and vim.fs.basename(filename) ~= basename) then
			return
		end
		vim.schedule(function()
			if watcher == state then
				check_file(bufnr)
			end
		end)
	end)
	if not ok then
		handle:close()
		return
	end
	watcher = state
end

local function schedule_reload(bufnr)
	if not pending[bufnr] or reload_scheduled[bufnr] then
		return
	end
	reload_scheduled[bufnr] = true
	vim.schedule(function()
		reload_scheduled[bufnr] = nil
		if not pending[bufnr] or not vim.api.nvim_buf_is_loaded(bufnr)
			or vim.bo[bufnr].modified or vim.bo[bufnr].buftype ~= ""
			or vim.api.nvim_buf_get_name(bufnr) == "" then
			return
		end
		local ok, err = pcall(vim.api.nvim_buf_call, bufnr, function()
			if vim.bo[bufnr].modified then
				return
			end
			set_pending(bufnr, nil)
			vim.cmd("silent edit!")
		end)
		if not ok then
			report_error("edit!", bufnr, err)
		end
	end)
end

function M.setup()
	local file_watch_group = vim.api.nvim_create_augroup("ExternalFileReload", { clear = true })

	vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter", "BufFilePost" }, {
		group = file_watch_group,
		callback = function(args)
			if args.event == "BufFilePost" then
				set_pending(args.buf, nil)
			end
			watch_current_file()
			check_current_file()
		end,
	})

	vim.api.nvim_create_autocmd("FocusGained", {
		group = file_watch_group,
		callback = check_current_file,
	})

	vim.api.nvim_create_autocmd("FileChangedShell", {
		group = file_watch_group,
		callback = function(args)
			if vim.v.fcs_reason ~= "conflict" then
				return
			end
			set_pending(args.buf, true)
			vim.v.fcs_choice = ""
		end,
	})

	-- Undo can make the buffer clean after checktime has already consumed the timestamp change.
	vim.api.nvim_create_autocmd("TextChanged", {
		group = file_watch_group,
		callback = function(args)
			if pending[args.buf] then
				schedule_reload(args.buf)
			end
		end,
	})

	vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost" }, {
		group = file_watch_group,
		callback = function(args)
			set_pending(args.buf, nil)
		end,
	})

	vim.api.nvim_create_autocmd("BufWipeout", {
		group = file_watch_group,
		callback = function(args)
			set_pending(args.buf, nil)
			reload_scheduled[args.buf] = nil
			if watcher and watcher.bufnr == args.buf then
				stop_watching()
			end
		end,
	})

	vim.api.nvim_create_autocmd("VimLeavePre", {
		group = file_watch_group,
		callback = stop_watching,
	})

	watch_current_file()
end

return M
