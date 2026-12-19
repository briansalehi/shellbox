-- abandoned
-- 'vimspector' -- duplicates nvim-gdb
-- 'ale' -- conflicts with already using vim.lsp
-- 'nvim-lspconfig' -- conflicts with already using vim.lsp
-- 'YouCompleteMe' -- conflicts with already using vim.lsp and nvim-cmp
-- 'coc.nvim' -- conflicts with already using vim.lsp
-- 'coq_nvim' -- conflicts with already using vim.lsp
-- 'nvim-terminal' -- conflicts with toggleterm required by cmake-tools
-- 'completion-nvim' -- outdated and unmaintained
-- 'ultisnips' -- conflicts with luasnip
-- 'vim-snippets' -- useless, required by ultisnips
-- 'vim-cmake' -- conflicts with cmake-tools
-- 'sanity.nvim' -- valgrind XML to quickfix, but 150KB with its own state/UI/picker layer,
--                 also covers clang sanitizers, and does not know cmake-tools' launch target
-- 'valgrind.vim' (alkino) -- drives valgrind through vim's python 2 interface, which nvim has never had
-- 'valgrind.vim' (vim-scripts) -- 2003 script, no quickfix, and its file resolver is an empty stub
-- 'vim-cpp-enhanced-highlight' -- conflicts with treesitter
-- 'gitdiff' -- replaced by diffview
-- 'tagbar' -- never configured, trouble's document symbols covers it
-- 'dashboard-nvim' -- installed but never setup(), so it never rendered
-- 'vim-commentary' -- nvim ships gc/gcc natively since 0.10
-- 'vim-airline' -- replaced by lualine

vim.pack.add({
    'https://github.com/briansalehi/scratchmath',
    'https://github.com/scottmckendry/cyberdream.nvim',
    'https://github.com/bluz71/vim-moonfly-colors',
    'https://github.com/Shatur/neovim-ayu',
    'https://github.com/folke/which-key.nvim',
    'https://github.com/nvim-lua/plenary.nvim',
    'https://github.com/nvim-tree/nvim-web-devicons',
    'https://github.com/nvim-telescope/telescope-fzf-native.nvim',
    'https://github.com/nvim-telescope/telescope.nvim',
    'https://github.com/nvim-telescope/telescope-ui-select.nvim',
    'https://github.com/nvim-treesitter/nvim-treesitter',
    'https://github.com/nvim-treesitter/nvim-treesitter-context',
    'https://github.com/farmergreg/vim-lastplace',
    'https://github.com/kylechui/nvim-surround',
    'https://github.com/hrsh7th/nvim-cmp',
    'https://github.com/hrsh7th/cmp-nvim-lsp',
    'https://github.com/hrsh7th/cmp-buffer',
    'https://github.com/L3MON4D3/LuaSnip',
    'https://github.com/saadparwaiz1/cmp_luasnip',
    'https://github.com/rafamadriz/friendly-snippets',
    'https://github.com/lewis6991/gitsigns.nvim',
    'https://github.com/sindrets/diffview.nvim',
    'https://github.com/NeogitOrg/neogit',
    'https://github.com/nvim-lualine/lualine.nvim',
    'https://github.com/rcarriga/nvim-notify',
    'https://github.com/nvim-lua/plenary.nvim',
    'https://github.com/stevearc/overseer.nvim',
    'https://github.com/akinsho/toggleterm.nvim',
    'https://github.com/Civitasv/cmake-tools.nvim',
    'https://github.com/stevearc/conform.nvim',
    'https://github.com/stevearc/oil.nvim',
    'https://github.com/dkarter/bullets.vim',
    'https://github.com/shime/vim-livedown',
    'https://github.com/szw/vim-maximizer',
    'https://github.com/p00f/clangd_extensions.nvim',
    'https://github.com/mfussenegger/nvim-dap',
    'https://github.com/rcarriga/nvim-dap-ui',
    'https://github.com/theHamsta/nvim-dap-virtual-text',
    'https://github.com/nvim-neotest/nvim-nio',
    'https://github.com/folke/flash.nvim',
    'https://github.com/folke/trouble.nvim',
    'https://github.com/folke/todo-comments.nvim',
    'https://github.com/kevinhwang91/nvim-bqf',
    'https://github.com/nvim-mini/mini.ai',
    'https://github.com/RRethy/vim-illuminate',
    'https://github.com/rmagatti/auto-session',
    'https://github.com/mbbill/undotree',
    { src = 'https://github.com/ThePrimeagen/harpoon', version = 'harpoon2' }
})

-- plugins.cmake must precede plugins.dap: the latter re-runs cmake-tools' register_dap_function() once nvim-dap exists.
require('plugins.colorscheme')
require('plugins.flashback')
require('plugins.ui')
require('plugins.telescope')
require('plugins.treesitter')
require('plugins.completion')
require('plugins.git')
require('plugins.cmake')
require('plugins.make')
require('plugins.esp-idf')
require('plugins.clangd')
require('plugins.dap')
require('plugins.format')
require('plugins.navigation')
require('plugins.diagnostics')
require('plugins.editor')
require('plugins.scratchmath')
require('plugins.valgrind')
require('plugins.agents')
