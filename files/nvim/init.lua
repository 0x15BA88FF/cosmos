vim.g.loaded_node_provider = 0
vim.g.loaded_perl_provider = 0
-- Ignore the user lua configuration
vim.opt.runtimepath:remove(vim.fn.stdpath("config")) -- ~/.config/nvim
vim.opt.runtimepath:remove(vim.fn.stdpath("config") .. "/after") -- ~/.config/nvim/after

-- Nixvim's internal module table
-- Can be used to share code throughout init.lua
local _M = {}

-- Set up globals {{{
do
    local nixvim_globals = { mapleader = " ", maplocalleader = "," }

    for k, v in pairs(nixvim_globals) do
        vim.g[k] = v
    end
end
-- }}}

-- Set up options {{{
do
    local nixvim_options = {
        breakindent = true,
        clipboard = "unnamedplus",
        colorcolumn = "80",
        completeopt = { "menu", "menuone", "noselect" },
        confirm = true,
        cursorline = true,
        expandtab = true,
        guifont = "JetBrainsMono Nerd Font:h11",
        ignorecase = true,
        list = true,
        listchars = { nbsp = "␣", tab = "» ", trail = "·" },
        number = true,
        relativenumber = true,
        scrolloff = 10,
        shiftround = true,
        shiftwidth = 2,
        showmode = false,
        signcolumn = "yes",
        smartcase = true,
        smartindent = true,
        spell = true,
        spelllang = "en_us",
        splitbelow = true,
        splitkeep = "screen",
        splitright = true,
        swapfile = false,
        tabstop = 2,
        termguicolors = true,
        timeoutlen = 300,
        undodir = "/home/null/.cache/nvim/undo",
        undofile = true,
        updatetime = 250,
        virtualedit = "block",
        winborder = "rounded",
        wrap = false,
    }

    for k, v in pairs(nixvim_options) do
        vim.opt[k] = v
    end
end
-- }}}

require("nvim-web-devicons").setup({})

-- vimtex {{{
do
    vim.g.vimtex_view_method = "zathura"
    vim.g.vimtex_compiler_method = "latexmk"
    vim.g.vimtex_quickfix_mode = 0
    vim.g.vimtex_mappings_prefix = "<localleader>l"
end
-- }}}

require("mini.base16").setup({
    palette = {
        base00 = "#191724",
        base01 = "#1f1d2e",
        base02 = "#26233a",
        base03 = "#6e6a86",
        base04 = "#908caa",
        base05 = "#e0def4",
        base06 = "#e0def4",
        base07 = "#524f67",
        base08 = "#eb6f92",
        base09 = "#f6c177",
        base0A = "#ebbcba",
        base0B = "#31748f",
        base0C = "#9ccfd8",
        base0D = "#c4a7e7",
        base0E = "#f6c177",
        base0F = "#524f67",
    },
})

-- Create autogroup for treesitter autocmds
local augroup = vim.api.nvim_create_augroup("nixvim_treesitter", { clear = true })

-- Detect nvim-treesitter API
local has_configs_module = pcall(require, "nvim-treesitter.configs")

if has_configs_module then
    require("nvim-treesitter.configs").setup({})
else
    -- Enable features via an autocommand for modern nvim-treesitter
    vim.api.nvim_create_autocmd("FileType", {
        group = augroup,
        pattern = "*",
        callback = function(args)
            local buf = args.buf
            local filetype = vim.bo[buf].filetype
            local lang = vim.treesitter.language.get_lang(filetype)
            if not lang then
                return
            end
            local has_parser = vim.treesitter.language.add(lang)
            if not has_parser then
                return
            end

            local function has_query(query_name)
                return vim.treesitter.query.get(lang, query_name) ~= nil
            end

            local function add_undo_ftplugin(command)
                vim.b.undo_ftplugin = (vim.b.undo_ftplugin and vim.b.undo_ftplugin .. " | " or "") .. command
            end

            local function is_disabled(disabled)
                if type(disabled) == "function" then
                    return disabled(lang, buf, filetype)
                elseif type(disabled) == "table" then
                    for _, disabled_language in ipairs(disabled) do
                        if disabled_language == lang or disabled_language == filetype then
                            return true
                        end
                    end
                end

                return false
            end

            local disabled_highlight = {}
            if has_query("highlights") and not is_disabled(disabled_highlight) then
                vim.treesitter.start(buf, lang)
                add_undo_ftplugin(("call v:lua.vim.treesitter.stop(%d)"):format(buf))

                local vim_syntax = false
                if vim_syntax == true or is_disabled(vim_syntax) then
                    vim.bo[buf].syntax = "ON"
                end
            end
            local disabled_indent = {}
            if has_query("indents") and not is_disabled(disabled_indent) then
                vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
                add_undo_ftplugin("setlocal indentexpr<")
            end
        end,
    })
end

require("telescope").setup({})

local __telescopeExtensions = {}
for i, extension in ipairs(__telescopeExtensions) do
    require("telescope").load_extension(extension)
end

require("render-markdown").setup({})

require("oil").setup({
    columns = { "icon" },
    delete_to_trash = true,
    float = { max_height = 30, max_width = 130 },
    keymaps = { ["<C-r>"] = "actions.refresh" },
    win_options = { signcolumn = "yes:2" },
})

require("nvim-autopairs").setup({})

require("luasnip").config.setup({ enable_autosnippets = true })

require("luasnip.loaders.from_lua").lazy_load({ paths = vim.g.nixvim_snippets })

require("lualine").setup({
    options = { component_separators = { left = "", right = "" }, section_separators = { left = "", right = "" } },
})

require("gitsigns").setup({})

require("cord").setup({})

slow_format_filetypes = slow_format_filetypes or {}
require("conform").setup({
    format_after_save = function(bufnr)
        if vim.g.disable_autoformat or vim.b[bufnr].disable_autoformat then
            return
        end
        if not slow_format_filetypes[vim.bo[bufnr].filetype] then
            return
        end
        return { lsp_fallback = true }
    end,
    format_on_save = function(bufnr)
        if vim.g.disable_autoformat or vim.b[bufnr].disable_autoformat then
            return
        end
        if slow_format_filetypes[vim.bo[bufnr].filetype] then
            return
        end
        local function on_format(err)
            if err and err:match("timeout$") then
                slow_format_filetypes[vim.bo[bufnr].filetype] = true
            end
        end
        return { timeout_ms = 200, lsp_fallback = true }, on_format
    end,
    formatters_by_ft = {
        _ = { "trim_whitespace", "trim_newlines" },
        bash = { "shellcheck", "shellharden", "shfmt" },
        cpp = { "clang_format" },
        css = { "prettier" },
        go = { "gofumpt", "goimports" },
        javascript = { "prettier" },
        json = { "prettier" },
        lua = { "stylua" },
        nix = { "nixfmt" },
        python = { "black" },
        tex = { "tex-fmt" },
        typescript = { "prettier" },
    },
    log_level = vim.log.levels.WARN,
    notify_no_formatters = false,
    notify_on_error = true,
})

require("colorizer").setup({ user_default_options = { tailwind = "both" } })

require("blink-cmp").setup({ appearance = { nerd_font_variant = "mono", use_nvim_cmp_as_default = true }, snippets = { preset = "luasnip" } })

if vim.g.neovide then
    vim.g.neovide_normal_opacity = 1.000000
end

local function __nixvim_lsp_on_attach(client, bufnr, event) end

vim.lsp.handlers["client/registerCapability"] = (function(overridden)
    return function(err, res, ctx, ...)
        local result = overridden(err, res, ctx, ...)
        local client = vim.lsp.get_client_by_id(ctx.client_id)
        if client == nil then
            return result
        end

        for bufnr, _ in pairs(client.attached_buffers) do
            __nixvim_lsp_on_attach(client, bufnr, {
                buf = bufnr,
                data = {
                    client_id = client.id,
                },
            })
        end

        return result
    end
end)(vim.lsp.handlers["client/registerCapability"])

-- Set up keybinds {{{
do
    local __nixvim_binds = {
        { action = "<cmd>Telescope buffers<cr>", key = "<leader>fb", mode = "n" },
        { action = "<cmd>Telescope command_history<cr>", key = "<leader>fc", mode = "n" },
        { action = "<cmd>Telescope diagnostics<cr>", key = "<leader>fd", mode = "n" },
        { action = "<cmd>Telescope find_files<cr>", key = "<leader>ff", mode = "n" },
        { action = "<cmd>Telescope git_branches<cr>", key = "<leader>fgb", mode = "n" },
        { action = "<cmd>Telescope git_commits<cr>", key = "<leader>fgc", mode = "n" },
        { action = "<cmd>Telescope git_files<cr>", key = "<leader>fgf", mode = "n" },
        { action = "<cmd>Telescope help_tags<cr>", key = "<leader>fh", mode = "n" },
        { action = "<cmd>Telescope keymaps<cr>", key = "<leader>fk", mode = "n" },
        { action = "<cmd>Telescope builtin<cr>", key = "<leader>fs", mode = "n" },
        { action = "<cmd>Telescope live_grep<cr>", key = "<leader>fw", mode = "n" },
        { action = "<cmd>nohlsearch<CR>", key = "<Esc>", mode = "n" },
        { action = "<gv", key = "<", mode = "v" },
        { action = ">gv", key = ">", mode = "v" },
        { action = "<cmd>cnext<CR>", key = "]q", mode = "n", options = { desc = "Next quickfix item" } },
        { action = "<cmd>cprev<CR>", key = "[q", mode = "n", options = { desc = "Previous quickfix item" } },
        { action = "<cmd>Oil<CR>", key = "<leader>e", mode = "n", options = { desc = "Explore current directory" } },
        {
            action = "<cmd>lua vim.diagnostic.open_float()<CR>",
            key = "<leader>d",
            mode = "n",
            options = { desc = "Show LSP diagnostics" },
        },
    }
    for i, map in ipairs(__nixvim_binds) do
        vim.keymap.set(map.mode, map.key, map.action, map.options)
    end
end
-- }}}

-- LSP {{{
do
    local __lspCapabilities = function()
        local capabilities = vim.lsp.protocol.make_client_capabilities()

        -- Capabilities configuration for blink-cmp
        capabilities = require("blink-cmp").get_lsp_capabilities(capabilities)

        return capabilities
    end

    local __setup = { capabilities = __lspCapabilities() }

    local __wrapConfig = function(cfg)
        if cfg == nil then
            cfg = __setup
        else
            cfg = vim.tbl_extend("keep", cfg, __setup)
        end
        return cfg
    end

    vim.lsp.config(
        "gopls",
        __wrapConfig({
            settings = {
                gopls = {
                    analyses = { shadow = true, unusedparams = true },
                    gofumpt = true,
                    hints = {
                        assignVariableTypes = true,
                        compositeLiteralFields = true,
                        compositeLiteralTypes = true,
                        constantValues = true,
                        functionTypeParameters = true,
                        parameterNames = true,
                        rangeVariableTypes = true,
                    },
                    staticcheck = true,
                },
            },
        })
    )
    vim.lsp.enable("gopls")
    vim.lsp.config("lua_ls", __wrapConfig({}))
    vim.lsp.enable("lua_ls")
    vim.lsp.config("nil_ls", __wrapConfig({}))
    vim.lsp.enable("nil_ls")
    vim.lsp.config("pyright", __wrapConfig({}))
    vim.lsp.enable("pyright")
    vim.lsp.config("rust_analyzer", __wrapConfig({}))
    vim.lsp.enable("rust_analyzer")
    vim.lsp.config("svelte", __wrapConfig({}))
    vim.lsp.enable("svelte")
    vim.lsp.config(
        "ts_ls",
        __wrapConfig({
            filetypes = {
                "javascript",
                "javascriptreact",
                "javascript.jsx",
                "typescript",
                "typescriptreact",
                "typescript.tsx",
            },
        })
    )
    vim.lsp.enable("ts_ls")
    vim.lsp.config(
        "texlab",
        __wrapConfig({
            settings = {
                texlab = {
                    build = { onSave = false },
                    chktex = { onOpenAndSave = true },
                },
            },
        })
    )
    vim.lsp.enable("texlab")
end
-- }}}

require("oil-git-status").setup({})

-- Set up autogroups {{
do
    local __nixvim_autogroups = { nixvim_binds_LspAttach = { clear = true }, nixvim_lsp_on_attach = { clear = false } }

    for group_name, options in pairs(__nixvim_autogroups) do
        vim.api.nvim_create_augroup(group_name, options)
    end
end
-- }}
-- Set up autocommands {{
do
    local __nixvim_autocommands = {
        {
            callback = function(event)
                do
                    -- client and bufnr are supplied to the builtin `on_attach` callback,
                    -- so make them available in scope for our global `onAttach` impl
                    local client = vim.lsp.get_client_by_id(event.data.client_id)
                    if client == nil then
                        return
                    end

                    __nixvim_lsp_on_attach(client, event.buf, event)
                end
            end,
            desc = "Run LSP onAttach",
            event = "LspAttach",
            group = "nixvim_lsp_on_attach",
        },
        {
            callback = function(args)
                do
                    vim.opt_local.conceallevel = 1
                end
            end,
            desc = "Conceal LaTeX commands",
            event = "FileType",
            pattern = "tex",
        },
        {
            callback = function(args)
                do
                    local __nixvim_binds = {
                        {
                            action = vim.lsp.buf.hover,
                            key = "K",
                            mode = "n",
                            options = { desc = "Lsp buf hover", silent = false },
                        },
                        {
                            action = vim.lsp.buf.definition,
                            key = "gd",
                            mode = "n",
                            options = { desc = "Lsp buf definition", silent = false },
                        },
                        {
                            action = vim.lsp.buf.implementation,
                            key = "gi",
                            mode = "n",
                            options = { desc = "Lsp buf implementation", silent = false },
                        },
                        {
                            action = vim.lsp.buf.references,
                            key = "gr",
                            mode = "n",
                            options = { desc = "Lsp buf references", silent = false },
                        },
                        {
                            action = vim.lsp.buf.type_definition,
                            key = "gt",
                            mode = "n",
                            options = { desc = "Lsp buf type_definition", silent = false },
                        },
                    }

                    for i, map in ipairs(__nixvim_binds) do
                        local options = vim.tbl_extend("keep", map.options or {}, { buffer = args.buf })
                        vim.keymap.set(map.mode, map.key, map.action, options)
                    end
                end
            end,
            desc = "Load keymaps for LspAttach",
            event = "LspAttach",
            group = "nixvim_binds_LspAttach",
        },
    }

    for _, autocmd in ipairs(__nixvim_autocommands) do
        vim.api.nvim_create_autocmd(autocmd.event, {
            group = autocmd.group,
            pattern = autocmd.pattern,
            buffer = autocmd.buffer,
            desc = autocmd.desc,
            callback = autocmd.callback,
            command = autocmd.command,
            once = autocmd.once,
            nested = autocmd.nested,
        })
    end
end
-- }}
