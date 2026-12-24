local M = {}
local buffers, watchers = {}, {}
local helper = vim.api.nvim_get_runtime_file("scripts/prettier-indent.cjs", false)[1]
local defaults = { tabWidth = 2, useTabs = false }

local function apply(buf, style)
	local bo = vim.bo[buf]
	bo.expandtab = not style.useTabs
	bo.shiftwidth = style.tabWidth
	bo.tabstop = style.tabWidth
	bo.softtabstop = -1
end

local function resolve(buf, state, revision)
	local info = require("conform").get_formatter_info("prettier", buf)
	local server = state.ft == "svelte" and not info.available
	local command = server and "svelteserver" or info.command
	local executable = vim.uv.fs_realpath(vim.fn.exepath(command))
	if not executable or vim.fn.executable("node") == 0 then
		return
	end

	-- JS configs run at file open. Restrict the helper to read-only Node permissions.
	local args = {
		"node", "--permission", "--allow-fs-read=*", helper,
		state.path, executable, server and "svelte" or "prettier",
	}
	local ok, err = pcall(vim.system, args, { cwd = info.cwd, text = true, timeout = 3000 }, vim.schedule_wrap(function(result)
		if buffers[buf] ~= state or revision ~= state.revision or not vim.api.nvim_buf_is_loaded(buf) then
			return
		end
		local ok, style = pcall(vim.json.decode, (result.stdout or ""):match("[^\n]+$") or "")
		if result.code ~= 0 or not ok or type(style) ~= "table" then
			local reason = vim.trim(result.stderr or "")
			if reason == "" then
				reason = "resolveConfig failed for " .. state.path
			end
			vim.notify_once("Prettier indent: " .. reason, vim.log.levels.WARN)
			return
		end
		state.style = style
		apply(buf, style)
	end))
	if not ok and buffers[buf] == state and revision == state.revision and vim.api.nvim_buf_is_loaded(buf) then
		vim.notify_once("Prettier indent: " .. tostring(err), vim.log.levels.WARN)
	end
end

local function refresh(buf, state)
	state.revision = state.revision + 1
	local revision = state.revision
	-- Coalesce the rename/write events of an atomic save.
	vim.defer_fn(function()
		if buffers[buf] ~= state or revision ~= state.revision then
			return
		end
		-- A shared config may affect hundreds of hidden buffers.
		state.deferred = #vim.fn.win_findbuf(buf) == 0
		if not state.deferred then
			resolve(buf, state, revision)
		end
	end, 50)
end

local function is_config(name)
	return name == ".editorconfig" or name == "package.json" or name == "package.yaml"
		or name:match("^%.prettierrc") or name:match("^prettier%.config%.")
end

-- Share directory watches across buffers. Watching the directory also catches
-- new or removed configs and replacements by rename.
local function watch(dir, buf)
	if not watchers[dir] then
		local handle = vim.uv.new_fs_event()
		if not handle then
			return
		end
		local users = {}
		local ok = handle:start(dir, {}, function(err, name)
			if not err and (not name or is_config(name)) then
				vim.schedule(function()
					for id in pairs(users) do
						local state = buffers[id]
						if state then
							refresh(id, state)
						end
					end
				end)
			end
		end)
		if not ok then
			handle:close()
			return
		end
		watchers[dir] = { handle = handle, users = users }
	end
	watchers[dir].users[buf] = true
end

local function forget(buf)
	local state = buffers[buf]
	if not state then
		return
	end
	buffers[buf] = nil
	for dir in vim.fs.parents(state.path) do
		local watcher = watchers[dir]
		if watcher then
			watcher.users[buf] = nil
			if not next(watcher.users) then
				watcher.handle:close()
				watchers[dir] = nil
			end
		end
	end
end

function M.setup(filetypes)
	local group = vim.api.nvim_create_augroup("PrettierIndent", { clear = true })
	vim.api.nvim_create_user_command("PrettierIndentRefresh", function(opts)
		if opts.bang then
			for buf, state in pairs(buffers) do
				refresh(buf, state)
			end
			return
		end
		local buf = vim.api.nvim_get_current_buf()
		local state = buffers[buf]
		if state then
			refresh(buf, state)
		end
	end, { bang = true, desc = "Refresh Prettier indentation for the current buffer (!: all buffers)" })
	vim.api.nvim_create_autocmd({ "FileType", "BufFilePost" }, {
		group = group,
		callback = function(ev)
			local buf = ev.buf
			local ft = vim.bo[buf].filetype
			local path = vim.api.nvim_buf_get_name(buf)
			local state = buffers[buf]
			if state and (state.ft ~= ft or state.path ~= path) then
				forget(buf)
				state = nil
			end
			if not filetypes[ft] or vim.bo[buf].buftype ~= "" or path:find("://", 1, true) then
				return
			end
			if ev.event == "FileType" then
				local undo = vim.b[buf].undo_ftplugin or ""
				local setting = "setlocal et< sw< ts< sts<"
				if not undo:find(setting, 1, true) then
					vim.b[buf].undo_ftplugin = (undo ~= "" and undo .. " | " or "") .. setting
				end
			end
			apply(buf, state and state.style or defaults)
			if path == "" or state then
				return
			end

			state = { path = path, ft = ft, revision = 0 }
			buffers[buf] = state
			for dir in vim.fs.parents(path) do
				watch(dir, buf)
			end
			refresh(buf, state)
		end,
	})
	vim.api.nvim_create_autocmd({ "BufUnload", "BufWipeout" }, {
		group = group,
		callback = function(ev) forget(ev.buf) end,
	})
	vim.api.nvim_create_autocmd("BufWinEnter", {
		group = group,
		callback = function(ev)
			local state = buffers[ev.buf]
			if state and state.deferred then
				refresh(ev.buf, state)
			end
		end,
	})
end

return M
