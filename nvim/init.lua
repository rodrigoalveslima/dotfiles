-- ========================================================================== --
-- ==                           1. BASIC OPTIONS                           == --
-- ========================================================================== --
vim.g.mapleader = " "           -- Global leader key
vim.g.maplocalleader = " "      -- Local leader key
vim.opt.number = true           -- Absolute line numbers
vim.opt.relativenumber = true   -- Relative line numbers
vim.opt.tabstop = 4             -- Tab character width
vim.opt.shiftwidth = 4          -- Indentation size
vim.opt.expandtab = true        -- Space insertion for tabs
vim.opt.termguicolors = true    -- 24-bit RGB support
vim.opt.mouse = 'a'             -- Mouse interaction
vim.opt.signcolumn = "yes"      -- Persistent sign column

-- ========================================================================== --
-- ==                    2. BOOTSTRAP THE MANAGER (LAZY.NVIM)              == --
-- ========================================================================== --
-- Path for plugin manager storage
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
-- Clone manager if directory is missing
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  vim.fn.system({ "git", "clone", "--filter=blob:none", "https://github.com/folke/lazy.nvim.git", "--branch=stable", lazypath })
end
-- Append manager to runtime path
vim.opt.rtp:prepend(lazypath)

-- ========================================================================== --
-- ==                         3. PLUGIN SPECIFICATIONS                     == --
-- ========================================================================== --
-- All plugin logic (setup, handlers, keymaps) is encapsulated in config blocks
-- to prevent nil value errors from asynchronous loading order.
require("lazy").setup({

  -- tokyonight.nvim: Color scheme; loaded eagerly as it must run before other UI
  {
    "folke/tokyonight.nvim",
    lazy = false,
    priority = 1000,
    config = function()
      vim.cmd([[colorscheme tokyonight-night]])
    end,
  },

  -- lualine.nvim: Statusline with devicon support
  {
    "nvim-lualine/lualine.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    config = function()
      require('lualine').setup({
        options = { theme = 'tokyonight', section_separators = '', component_separators = '|' },
      })
    end,
  },

  -- resession.nvim: Session persistence manager
  {
    "stevearc/resession.nvim",
    config = function()
      local resession = require('resession')
      resession.setup()
      -- Restore session on bare startup, lint restored buffers, then open file tree
      vim.api.nvim_create_autocmd("VimEnter", {
        callback = function()
          if vim.fn.argc() == 0 then
            resession.load(vim.fn.getcwd(), { dir = "dirsession", silence_errors = true })
            -- Lint restored buffers: session restore skips BufReadPost so linters never run
            vim.schedule(function()
              for _, buf in ipairs(vim.api.nvim_list_bufs()) do
                if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buflisted then
                  vim.api.nvim_buf_call(buf, function() require('lint').try_lint() end)
                end
              end
            end)
          end
          require('nvim-tree.api').tree.open({ find_file = true })
        end,
      })
      -- Persist directory-scoped session before exit
      vim.api.nvim_create_autocmd("VimLeavePre", {
        callback = function()
          resession.save(vim.fn.getcwd(), { dir = "dirsession", notify = false })
        end,
      })
      -- Session keybindings
      vim.keymap.set('n', '<leader>qs', resession.save,   { desc = 'Session: Save' })
      vim.keymap.set('n', '<leader>ql', resession.load,   { desc = 'Session: Load' })
      vim.keymap.set('n', '<leader>qd', resession.delete, { desc = 'Session: Delete' })
    end,
  },

  -- nvim-dap-ui: Debugger UI; owns DAP configuration to ensure load order
  {
    "rcarriga/nvim-dap-ui",
    dependencies = { "mfussenegger/nvim-dap", "nvim-neotest/nvim-nio" },
    config = function()
      local dap   = require('dap')
      local dapui = require('dapui')
      dapui.setup()

      -- Automated UI open/close on session lifecycle events
      dap.listeners.after.event_initialized["dapui_config"]  = function() dapui.open() end
      dap.listeners.before.event_terminated["dapui_config"]  = function() dapui.close() end
      dap.listeners.before.event_exited["dapui_config"]      = function() dapui.close() end

      -- Adapter definitions; paths resolved from mason binary directory
      dap.adapters.codelldb = {
        type = 'server', port = "${port}",
        executable = { command = vim.fn.stdpath("data") .. '/mason/bin/codelldb', args = { "--port", "${port}" } },
      }
      dap.adapters.go = {
        type = 'executable', command = 'node',
        args = { vim.fn.stdpath("data") .. '/mason/packages/delve/extension/dist/debugAdapter.js' },
      }
      -- readapt is not in the mason registry; install via: gem install readapt
      dap.adapters.ruby   = { type = 'executable', command = 'bundle', args = { 'exec', 'readapt', 'stdio' } }
      dap.adapters.python = { type = 'executable', command = vim.fn.stdpath("data") .. '/mason/bin/debugpy-adapter' }
      dap.adapters.lua    = {
        type = 'executable', command = 'node',
        args = { vim.fn.stdpath("data") .. '/mason/packages/local-lua-debugger-vscode/extension/extension/debugAdapter.js' },
      }

      -- Debug launch configurations by filetype
      dap.configurations.cpp    = {
        { name = "Launch file", type = "codelldb", request = "launch",
          program = function() return vim.fn.input('Path: ', vim.fn.getcwd() .. '/', 'file') end,
          cwd = '${workspaceFolder}', stopOnEntry = false },
      }
      dap.configurations.c      = dap.configurations.cpp
      dap.configurations.rust   = dap.configurations.cpp
      dap.configurations.go     = { { type = "go",     name = "Debug", request = "launch", program = "${file}" } }
      dap.configurations.ruby   = { { type = "ruby",   name = "Debug", request = "launch", program = "${file}" } }
      dap.configurations.python = {
        { type = "python", request = "launch", name = "Launch file",
          program = "${file}", pythonPath = function() return 'python3' end },
      }
      dap.configurations.lua    = {
        { type = 'lua', request = 'launch', name = 'Debug', program = { lua = 'lua5.1', file = '${file}' } },
      }

      -- Debugger keybindings
      vim.keymap.set('n', '<leader>dc', dap.continue,          { desc = 'Debug: Continue' })
      vim.keymap.set('n', '<leader>dl', dap.step_over,         { desc = 'Debug: Step Over' })
      vim.keymap.set('n', '<leader>di', dap.step_into,         { desc = 'Debug: Step Into' })
      vim.keymap.set('n', '<leader>do', dap.step_out,          { desc = 'Debug: Step Out' })
      vim.keymap.set('n', '<leader>db', dap.toggle_breakpoint, { desc = 'Debug: Toggle Breakpoint' })
      vim.keymap.set('n', '<leader>du', dapui.toggle,          { desc = 'Debug: Toggle UI' })
    end,
  },

  -- trouble.nvim: Diagnostic list panel
  {
    "folke/trouble.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    config = function()
      require('trouble').setup({
        auto_close = true,  -- Close panel when all diagnostics are resolved
      })
      -- Auto-open diagnostics panel whenever diagnostics appear
      vim.api.nvim_create_autocmd("DiagnosticChanged", {
        callback = function()
          if #vim.diagnostic.get() == 0 then return end
          if not require('trouble').is_open() then
            vim.schedule(function()
              require('trouble').open({ mode = 'diagnostics', focus = false })
            end)
          end
        end,
      })
    end,
  },

  -- nvim-lint: Asynchronous linter engine
  {
    "mfussenegger/nvim-lint",
    config = function()
      local lint = require('lint')
      -- Tell pylint to recognize packages installed in .env venv
      local pylint = require('lint').linters.pylint
      local venv_site = vim.fn.glob(vim.fn.getcwd() .. '/.env/lib/python*/site-packages')
      if venv_site ~= '' then
        table.insert(pylint.args, '--init-hook')
        table.insert(pylint.args, 'import sys; sys.path.insert(0, "' .. venv_site .. '"); sys.path.insert(0, "' .. vim.fn.getcwd() .. '")')
      end
      -- Filetype to linter mapping
      -- cppcheck is not in the mason registry; install via: brew install cppcheck
      lint.linters_by_ft = {
        python = { 'pylint' },
        go     = { 'revive' },
        ruby   = { 'rubocop' },
        lua    = { 'selene' },
        c      = { 'cppcheck' },
        cpp    = { 'cppcheck' },
      }
      -- Trigger linting on save, open, and insert-leave
      vim.api.nvim_create_autocmd({ "BufWritePost", "BufReadPost", "InsertLeave" }, {
        callback = function() if not vim.g.disable_linting then lint.try_lint() end end,
      })
    end,
  },

  -- mason-tool-installer.nvim: Automated external binary installer
  {
    "WhoIsSethDaniel/mason-tool-installer.nvim",
    config = function()
      require('mason-tool-installer').setup({
        ensure_installed = {
          'pylint', 'revive', 'rubocop', 'selene',
          'debugpy', 'codelldb', 'delve', 'local-lua-debugger-vscode',
        },
      })
    end,
  },

  -- telescope.nvim: Fuzzy finder and picker UI
  {
    "nvim-telescope/telescope.nvim",
    dependencies = { "nvim-lua/plenary.nvim" },
    config = function()
      local ts = require('telescope.builtin')
      vim.keymap.set('n', '<leader><space>', ts.find_files, { desc = 'Find Files' })
      vim.keymap.set('n', '<leader>/',       ts.live_grep,  { desc = 'Grep in Files' })
    end,
  },

  -- nvim-tree.lua: File system explorer
  {
    "nvim-tree/nvim-tree.lua",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    config = function()
      require('nvim-tree').setup()
    end,
  },

  -- nvim-treesitter: Incremental syntax parser and highlighter
  {
    "nvim-treesitter/nvim-treesitter",
    build = ":TSUpdate",
    main = "nvim-treesitter",
    opts = { highlight = { enable = true }, indent = { enable = true } },
  },

  -- nvim-lspconfig: Community-maintained LSP server configurations
  { "neovim/nvim-lspconfig" },

  -- mason.nvim: LSP/linter/debugger binary manager
  { "williamboman/mason.nvim", config = true },

  -- mason-lspconfig.nvim: Bridge between mason and nvim-lspconfig
  {
    "williamboman/mason-lspconfig.nvim",
    dependencies = { "williamboman/mason.nvim", "neovim/nvim-lspconfig", "hrsh7th/cmp-nvim-lsp" },
    config = function()
      require('mason-lspconfig').setup({
        ensure_installed = { "pyright", "clangd", "gopls", "ruby_lsp", "rust_analyzer", "lua_ls" },
        handlers = {
          -- Default handler: inject cmp capabilities into every server
          function(server_name)
            local opts = { capabilities = require('cmp_nvim_lsp').default_capabilities() }
            -- Suppress unknown-global diagnostics for the Lua runtime environment
            if server_name == "lua_ls" then
              opts.settings = { Lua = { diagnostics = { globals = { 'vim' } } } }
            end
            require('lspconfig')[server_name].setup(opts)
          end,
        },
      })
    end,
  },

  -- nvim-cmp: Completion engine with snippet and LSP source integration
  {
    "hrsh7th/nvim-cmp",
    dependencies = {
      "hrsh7th/cmp-nvim-lsp",
      "hrsh7th/cmp-buffer",
      "hrsh7th/cmp-path",
      "L3MON4D3/LuaSnip",
      "saadparwaiz1/cmp_luasnip",
    },
    config = function()
      local cmp     = require('cmp')
      local luasnip = require('luasnip')
      cmp.setup({
        snippet = { expand = function(args) luasnip.lsp_expand(args.body) end },
        mapping = cmp.mapping.preset.insert({
          ['<C-Space>'] = cmp.mapping.complete(),
          ['<CR>']      = cmp.mapping.confirm({ select = true }),
          -- Tab: advance completion list or expand/jump snippet
          ['<Tab>'] = cmp.mapping(function(fallback)
            if cmp.visible() then cmp.select_next_item()
            elseif luasnip.expand_or_jumpable() then luasnip.expand_or_jump()
            else fallback() end
          end, { 'i', 's' }),
          -- Shift-Tab: retreat completion list or jump back in snippet
          ['<S-Tab>'] = cmp.mapping(function(fallback)
            if cmp.visible() then cmp.select_prev_item()
            elseif luasnip.jumpable(-1) then luasnip.jump(-1)
            else fallback() end
          end, { 'i', 's' }),
        }),
        sources = {
          { name = 'nvim_lsp' },
          { name = 'luasnip' },
          { name = 'buffer' },
          { name = 'path' },
        },
      })
      -- Toggle auto-completion globally
      vim.keymap.set('n', '<leader>tc', function()
        if vim.g.cmp_enabled == false then
          vim.g.cmp_enabled = true
          require('cmp').setup({ enabled = true })
          vim.notify('Completion enabled')
        else
          vim.g.cmp_enabled = false
          require('cmp').setup({ enabled = false })
          vim.notify('Completion disabled')
        end
      end, { desc = 'Toggle completion (global)' })
    end,
  },

  -- toggleterm.nvim: Persistent terminal window manager
  { "akinsho/toggleterm.nvim", version = "*", config = true },

  -- gitsigns.nvim: Git diff indicators in the sign column
  {
    "lewis6991/gitsigns.nvim",
    config = function()
      local gs = require('gitsigns')
      gs.setup()
      -- Hunk-level git operation keybindings
      vim.keymap.set('n', '<leader>ghp', gs.preview_hunk,    { desc = 'Git: Preview Hunk' })
      vim.keymap.set('n', '<leader>ghr', gs.reset_hunk,      { desc = 'Git: Reset Hunk' })
      vim.keymap.set('n', '<leader>ghs', gs.stage_hunk,      { desc = 'Git: Stage Hunk' })
      vim.keymap.set('n', '<leader>ghu', gs.undo_stage_hunk, { desc = 'Git: Undo Stage Hunk' })
    end,
  },

  -- neogit: Full-featured git interface with diffview integration
  {
    "NeogitOrg/neogit",
    dependencies = { "nvim-lua/plenary.nvim", "sindrets/diffview.nvim", "nvim-telescope/telescope.nvim" },
    config = true,
  },

})

-- ========================================================================== --
-- ==                               4. KEYBINDINGS                          == --
-- ========================================================================== --
-- Non-plugin-specific and command-string mappings defined here.
-- Plugin-API mappings reside inside each plugin's config block above.
local key = vim.keymap.set

-- UI and navigation
key('n', '<leader>e',  ':NvimTreeToggle<CR>',              { desc = 'Toggle File Tree' })
key('n', '<C-/>',      ':ToggleTerm<CR>',                  { desc = 'Toggle Terminal' })
key('t', '<C-/>',      [[<C-\><C-n>:ToggleTerm<CR>]],      { desc = 'Close Terminal' })

-- Git and diagnostics (command-string form; no runtime require needed)
key('n', '<leader>gg', ':Neogit<CR>',                      { desc = 'Open Neogit Status' })
key('n', '<leader>xx', '<cmd>Trouble diagnostics toggle<cr>', { desc = 'Diagnostics (Trouble)' })

-- Toggle linter state
key('n', '<leader>tl', function()
  vim.g.disable_linting = not vim.g.disable_linting
  print("Linting: " .. (vim.g.disable_linting and "OFF" or "ON"))
end, { desc = 'Toggle Linting' })

-- ========================================================================== --
-- ==                           5. LSP ATTACH HOOKS                         == --
-- ========================================================================== --
-- Buffer-local LSP keybindings registered on LspAttach; deferred require of
-- telescope is safe here because the autocmd fires after all plugins load.
vim.api.nvim_create_autocmd('LspAttach', {
  callback = function(ev)
    local nmap = function(keys, func, desc)
      vim.keymap.set('n', keys, func, { buffer = ev.buf, desc = 'LSP: ' .. desc })
    end
    nmap('gd',          vim.lsp.buf.definition,                        'Goto Definition')
    nmap('gr',          require('telescope.builtin').lsp_references,   'Goto References')
    nmap('K',           vim.lsp.buf.hover,                             'Hover Documentation')
    nmap('<leader>cr',  vim.lsp.buf.rename,                            'Rename Symbol')
    nmap('<leader>ca',  vim.lsp.buf.code_action,                       'Code Action')
  end,
})

-- ========================================================================== --
-- ==              APPENDIX: KEYBINDINGS (TECHNICAL REFERENCE)              == --
-- ========================================================================== --
--
-- LEADER KEY: <Space>
--
-- [ UI & NAVIGATION ]
--   <leader>e          n    Toggle file explorer (NvimTree)
--   <C-/>              n    Open / toggle terminal (ToggleTerm)
--   <C-/>              t    Exit terminal insert mode and close (ToggleTerm)
--
-- [ TELESCOPE ]
--   <leader><space>    n    Find files (fuzzy)
--   <leader>/          n    Live grep across project
--
-- [ GIT — Neogit ]
--   <leader>gg         n    Open Neogit status buffer
--
-- [ GIT — Gitsigns (hunk-level) ]
--   <leader>ghp        n    Preview hunk
--   <leader>ghr        n    Reset hunk to HEAD
--   <leader>ghs        n    Stage hunk
--   <leader>ghu        n    Undo staged hunk
--
-- [ DIAGNOSTICS ]
--   <leader>xx         n    Toggle Trouble diagnostics panel
--
-- [ DEBUGGER — DAP ]
--   <leader>dc         n    Continue / start debug session
--   <leader>dl         n    Step over
--   <leader>di         n    Step into
--   <leader>do         n    Step out
--   <leader>db         n    Toggle breakpoint at cursor
--   <leader>du         n    Toggle DAP UI panel
--
-- [ LSP (buffer-local; active after LspAttach) ]
--   gd                 n    Go to definition
--   gr                 n    Go to references (Telescope picker)
--   K                  n    Hover documentation popup
--   <leader>cr         n    Rename symbol under cursor
--   <leader>ca         n    Code action menu
--
-- [ COMPLETION — nvim-cmp ]
--   <C-Space>          i    Force-open completion menu
--   <CR>               i    Confirm selected item
--   <Tab>              i/s  Next item / expand or advance snippet
--   <S-Tab>            i/s  Previous item / retreat in snippet
--   <leader>tc         n    Toggle completion on/off (global)
--
-- [ SESSION — Resession ]
--   <leader>qs         n    Save current session
--   <leader>ql         n    Load a saved session
--   <leader>qd         n    Delete a saved session
--
-- [ LINTING ]
--   <leader>tl         n    Toggle linter on / off (global flag)
