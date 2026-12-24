vim.api.nvim_create_autocmd("PackChanged", {
	group = vim.api.nvim_create_augroup("my_nvim_treesitter_pack", { clear = true }),
	callback = function(ev)
		local name, kind = ev.data.spec.name, ev.data.kind
		if name ~= "nvim-treesitter" or (kind ~= "install" and kind ~= "update") then
			return
		end
		if not ev.data.active then
			vim.cmd.packadd("nvim-treesitter")
		end
		vim.cmd.TSUpdate()
	end,
})

require("plugins.treesitter")
require("plugins.colorscheme")
require("plugins.completion")
require("plugins.lsp")
require("plugins.rust")
require("plugins.dap")
require("plugins.dap-go")
require("plugins.dap-python")
require("plugins.neotest")
require("plugins.lint")
require("plugins.formatting")
require("plugins.ui")
require("plugins.fzf")
require("plugins.noice")
require("plugins.which-key")
require("plugins.nvim-neo-tree")
require("plugins.nvim-autopairs")
require("plugins.dashboard")
require("plugins.tmux")
require("plugins.treesitter-textobjects")
require("plugins.indent-guides")
require("plugins.git")
