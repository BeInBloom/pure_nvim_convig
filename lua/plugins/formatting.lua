vim.pack.add({
    "https://github.com/stevearc/conform.nvim",
})

local prettier_filetypes = {
    "html",
    "css",
    "scss",
    "less",
    "javascript",
    "javascriptreact",
    "typescript",
    "typescriptreact",
}

local lsp_format_priority = {
    "ruff",
    "lua_ls",
    "gopls",
    "rust-analyzer",
}

local formatters_by_ft = {}

for _, filetype in ipairs(prettier_filetypes) do
    formatters_by_ft[filetype] = { "prettier" }
end

formatters_by_ft.svelte = { "prettier", lsp_format = "fallback", name = "svelte" }

local function prettier_config(bufnr)
    if vim.bo[bufnr].filetype ~= "svelte" then
        return nil
    end

    local command, plugin
    for dir in vim.fs.parents(vim.api.nvim_buf_get_name(bufnr)) do
        local modules = dir .. "/node_modules"
        local bin = modules .. "/.bin/prettier"
        local entry = modules .. "/prettier-plugin-svelte/plugin.js"
        if not command and vim.fn.executable(bin) == 1 then
            command = bin
        end
        if not plugin and vim.fn.filereadable(entry) == 1 then
            plugin = entry
        end
        if command and plugin then
            return { command = command, prepend_args = { "--plugin", plugin } }
        end
    end

    local mason = vim.fn.stdpath("data") .. "/mason"
    command = mason .. "/bin/prettier"
    plugin = mason .. "/packages/prettier/node_modules/prettier-plugin-svelte/plugin.js"
    if vim.fn.executable(command) == 1 and vim.fn.filereadable(plugin) == 1 then
        return { command = command, prepend_args = { "--plugin", plugin } }
    end

    -- Conform falls back only when the formatter is unavailable, not when it fails.
    return { condition = function() return false end }
end

local function get_lsp_format_client(bufnr)
    local clients = vim.lsp.get_clients({
        bufnr = bufnr,
        method = "textDocument/formatting",
    })

    if #clients == 0 then
        return nil
    end

    local clients_by_name = {}
    for _, client in ipairs(clients) do
        clients_by_name[client.name] = client
    end

    for _, name in ipairs(lsp_format_priority) do
        if clients_by_name[name] then
            return clients_by_name[name]
        end
    end

    table.sort(clients, function(left, right)
        return left.name < right.name
    end)

    return clients[1]
end

local function format_opts(bufnr)
    local client
    if vim.bo[bufnr].filetype ~= "svelte" then
        client = get_lsp_format_client(bufnr)
    end

    return {
        bufnr = bufnr,
        timeout_ms = 3000,
        lsp_format = "fallback",
        id = client and client.id,
    }
end

require("conform").setup({
    formatters_by_ft = formatters_by_ft,
    format_on_save = format_opts,
    formatters = { prettier = prettier_config },
})

require("actions.prettier_indent").setup(formatters_by_ft)

vim.keymap.set("n", "<leader>lf", function()
    require("conform").format(format_opts(vim.api.nvim_get_current_buf()))
end, {
    desc = "Format buffer",
})
