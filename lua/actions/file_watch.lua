local M = {}

-- Watch the directory rather than the file: many editors replace files by rename.
local watcher, watched_buffer, watched_path
local check_scheduled = false

local function stop_watching()
	if watcher then
		watcher:stop()
		watcher:close()
		watcher = nil
	end
	watched_buffer, watched_path = nil, nil
	check_scheduled = false
end

local function check_current_file()
	local bufnr = vim.api.nvim_get_current_buf()
	if vim.bo[bufnr].buftype ~= "" or vim.api.nvim_buf_get_name(bufnr) == "" then
		return
	end
	-- Never replace unsaved edits with an externally changed version.
	if vim.bo[bufnr].modified then
		vim.b[bufnr].pending_external_check = true
		return
	end
	vim.cmd("checktime " .. bufnr)
	vim.b[bufnr].pending_external_check = nil
end

local function watch_current_file()
	local bufnr = vim.api.nvim_get_current_buf()
	local name = vim.api.nvim_buf_get_name(bufnr)
	local path = name ~= "" and vim.fn.fnamemodify(name, ":p") or nil
	if watcher and bufnr == watched_buffer and path == watched_path then
		return
	end

	stop_watching()
	if not path or vim.bo[bufnr].buftype ~= "" then
		return
	end

	local fs_event = vim.uv.new_fs_event()
	if not fs_event then
		return
	end
	local real_path = vim.uv.fs_realpath(path) or path
	local basename = vim.fs.basename(real_path)
	-- A symlink's own directory never sees the target change.
	local watch_dir = vim.fs.dirname(real_path)
	local ok = fs_event:start(watch_dir, {}, function(err, filename)
		if err or (filename and vim.fs.basename(filename) ~= basename) then
			return
		end
		if check_scheduled then
			return
		end
		check_scheduled = true
		vim.schedule(function()
			check_scheduled = false
			if watcher == fs_event and watched_path == path then
				check_current_file()
			end
		end)
	end)
	if not ok then
		fs_event:close()
		return
	end
	watcher, watched_buffer, watched_path = fs_event, bufnr, path
end

function M.setup()
	local file_watch_group = vim.api.nvim_create_augroup("ExternalFileReload", { clear = true })

	vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter", "BufFilePost" }, {
		group = file_watch_group,
		callback = function()
			watch_current_file()
			check_current_file()
		end,
	})

	vim.api.nvim_create_autocmd("FocusGained", {
		group = file_watch_group,
		callback = check_current_file,
	})

	-- Undo can make the buffer clean again without another filesystem event.
	vim.api.nvim_create_autocmd("TextChanged", {
		group = file_watch_group,
		callback = function(args)
			local buf = args.buf
			if not vim.b[buf].pending_external_check or vim.bo[buf].modified then
				return
			end
			vim.schedule(function()
				if vim.api.nvim_get_current_buf() == buf and vim.b[buf].pending_external_check then
					check_current_file()
				end
			end)
		end,
	})

	vim.api.nvim_create_autocmd("BufWritePost", {
		group = file_watch_group,
		callback = function(args)
			vim.b[args.buf].pending_external_check = nil
		end,
	})

	vim.api.nvim_create_autocmd("BufWipeout", {
		group = file_watch_group,
		callback = function(args)
			if args.buf == watched_buffer then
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
