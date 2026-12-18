local M = {}

local function tag_query(ft)
	local lang = vim.treesitter.language.get_lang(ft)
	local ok, query = pcall(vim.treesitter.query.get, lang, "textobjects")
	if ok and query and vim.list_contains(query.captures, "tag.outer") then
		return query
	end
end

local function enclosing_tag()
	local query = tag_query(vim.bo.filetype)
	local parser = vim.treesitter.get_parser(0)
	if not query or not parser then
		return
	end

	local row, col = unpack(vim.api.nvim_win_get_cursor(0))
	row = row - 1
	local root = parser:parse({ row, row + 1 })[1]:root()
	local closest
	for id, node in query:iter_captures(root, 0, row, row + 1) do
		if query.captures[id] == "tag.outer" and vim.treesitter.is_in_node_range(node, row, col)
			and (not closest or vim.treesitter.node_contains(closest, { node:range() })) then
			closest = node
		end
	end
	return closest
end

local closing_tag = { start_tag = "end_tag", jsx_opening_element = "jsx_closing_element" }

local function select_tag(inner)
	local tag = enclosing_tag()
	if not tag then
		return
	end

	local sr, sc, er, ec = tag:range()
	if inner then
		-- An empty element has no @tag.inner. Never search outside this pair.
		local open = tag:named_child(0)
		local close = tag:named_child(tag:named_child_count() - 1)
		if not open or not close or close:missing() or closing_tag[open:type()] ~= close:type() then
			return
		end
		sr, sc = open:end_()
		er, ec = close:start()
		if sr == er and sc == ec then
			return
		end
	end

	if vim.fn.mode() ~= "v" then
		vim.cmd.normal({ "v", bang = true })
	end
	vim.api.nvim_win_set_cursor(0, { sr + 1, sc })
	vim.cmd.normal({ "o", bang = true })
	if vim.o.selection ~= "exclusive" then
		if ec == 0 then
			er = er - 1
			ec = #vim.fn.getline(er + 1)
		else
			ec = ec - 1
		end
	end
	vim.api.nvim_win_set_cursor(0, { er + 1, ec })
end

local function inner_tag() select_tag(true) end
local function outer_tag() select_tag(false) end

function M.setup()
	vim.api.nvim_create_autocmd("FileType", {
		group = vim.api.nvim_create_augroup("my_tag_textobjects", { clear = true }),
		callback = function(args)
			local enabled = tag_query(args.match)
			for lhs, callback in pairs({ it = inner_tag, at = outer_tag }) do
				for _, mode in ipairs({ "x", "o" }) do
					if enabled then
						vim.keymap.set(mode, lhs, callback, {
							buffer = args.buf, desc = lhs == "it" and "Tag inner" or "Tag outer",
						})
					elseif vim.fn.maparg(lhs, mode, false, true).callback == callback then
						vim.keymap.del(mode, lhs, { buffer = args.buf })
					end
				end
			end
		end,
	})
end

return M
