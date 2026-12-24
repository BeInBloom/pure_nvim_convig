require("plugins.fzf")

local fzf_config = require("fzf-lua.config")
local fzf_actions = require("fzf-lua.actions")
local normalized = fzf_config.normalize_opts({ no_hide = true }, "files")
local fzf_keys = normalized.keymap.fzf
local file_actions = normalized.actions

local function action_fn(action)
	return type(action) == "table" and action.fn or action
end

assert(fzf_keys["ctrl-t"] == nil, "ctrl-t must remain available to the file tabedit action")
assert(fzf_keys["alt-g"] == "first" and fzf_keys["alt-G"] == "last")
assert(fzf_keys["ctrl-q"] == "select-all+accept")
assert(action_fn(file_actions["ctrl-t"]) == fzf_actions.file_tabedit)
assert(file_actions["ctrl-i"] == nil and file_actions["ctrl-h"] == nil)
assert(action_fn(file_actions["ctrl-q"]) == fzf_actions.file_sel_to_qf)
assert(action_fn(file_actions.enter) == fzf_actions.file_edit_or_qf)

local ignore = file_actions["alt-i"]
local hidden = file_actions["alt-h"]
assert(type(ignore) == "table" and ignore.fn == fzf_actions.toggle_ignore, vim.inspect(ignore))
assert(ignore.reuse == true and ignore.header == false)
assert(type(hidden) == "table" and hidden.fn == fzf_actions.toggle_hidden)
assert(hidden.reuse == true and hidden.header == false)

require("plugins.completion")

local function insert_map(lhs)
	return vim.fn.maparg(lhs, "i", false, true)
end

assert(vim.wait(5000, function()
	vim.api.nvim_exec_autocmds("InsertEnter", { buffer = 0 })
	local mapping = insert_map("<C-e>")
	return mapping.buffer == 1 and type(mapping.callback) == "function"
end), "Blink insert mappings were not installed")

local cmp = require("blink.cmp")
assert(not cmp.is_visible(), "The completion menu must start hidden")
local ctrl_e = insert_map("<C-e>")
local native_ctrl_e = vim.api.nvim_replace_termcodes("<C-e>", true, true, true)
assert(ctrl_e.callback() == native_ctrl_e, "Hidden-menu ctrl-e must fall back to native i_CTRL-E")

local enter = insert_map("<CR>")
assert(enter.buffer == 1 and type(enter.callback) == "function")
local native_enter = vim.api.nvim_replace_termcodes("<CR>", true, true, true)
assert(enter.callback() == native_enter, "Hidden-menu enter must retain its fallback")

local accept = cmp.accept
local accept_calls = 0
cmp.accept = function()
	accept_calls = accept_calls + 1
	return true
end
local ok, result = pcall(enter.callback)
cmp.accept = accept
assert(ok, result)
assert(accept_calls == 1, "Enter must try Blink accept before falling back")
assert(result == nil, "A handled accept must not trigger the enter fallback")
