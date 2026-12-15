-- tree sitter
-- nvim-treesitter's install() is a no-op when a parser is already present
-- (config.get_installed() counts parser .so files, not query symlinks), so a
-- cpp parser with no runtime/queries/cpp/highlights.scm silently loses all
-- C++ syntax colors. force only when cpp highlighting query is missing;
-- :wait() blocks until the async install finishes before FileType fires
-- vim.treesitter.start() below.
local cpp_query_missing = #vim.api.nvim_get_runtime_file("queries/cpp/highlights.scm", true) == 0
require('nvim-treesitter').install(
    { "c", "cpp", "lua", "cmake", "python", "rust", "bash" },
    { force = cpp_query_missing }
):wait(300000)

-- PostgreSQL, which nvim-treesitter does not list: `postgres` for the SQL, and
-- `plpgsql`, which it injects into function bodies. They follow the main branch:
-- with no revision to compare, every :TSUpdate rebuilds both from its latest commit.
-- generate: the repo keeps postgres' parser.c in Git LFS, absent from the download.
vim.api.nvim_create_autocmd('User', {
    pattern = 'TSUpdate',
    callback = function()
        local parsers = require('nvim-treesitter.parsers')
        for _, lang in ipairs({ 'postgres', 'plpgsql' }) do
            parsers[lang] = {
                install_info = {
                    url = 'https://github.com/gmr/tree-sitter-postgres',
                    branch = 'main',
                    location = lang,
                    queries = lang .. '/queries',
                    generate = lang == 'postgres',
                },
            }
        end
    end,
})

-- Not waited for: postgres is a large grammar, and building it would hold up startup.
if vim.fn.executable('tree-sitter') == 1 then
    require('nvim-treesitter').install({ 'postgres', 'plpgsql' })
end

vim.filetype.add({ extension = { pgsql = 'pgsql' } })
vim.treesitter.language.register('postgres', 'pgsql')

vim.api.nvim_create_autocmd('FileType', {
    pattern = { 'c', 'cpp', 'lua', 'cmake', 'python', 'rust', 'pgsql' },
    callback = function()
        pcall(vim.treesitter.start)
    end,
})

-- nvim-treesitter-context - pin the enclosing scope to the top of the window
-- Standalone: it reads vim.treesitter directly and never requires a
-- nvim-treesitter module, so the master/main split does not affect it.
-- max_lines defaults to 0 (no limit), which eats the window in deeply nested
-- C++; 3 keeps the cost bounded. trim_scope 'outer' drops the class line first
-- and keeps the function and loop, which is the part you lose while scrolling.
require('treesitter-context').setup({
    max_lines = 3,
    min_window_height = 20,   -- no context in short splits
    trim_scope = 'outer',
    separator = '-',
})

-- [c jumps to the context line. Diff mode binds [c to the previous hunk, so
-- fall through to the builtin there rather than shadowing it for diffview.
vim.keymap.set('n', '[c', function()
    if vim.wo.diff then return '[c' end
    require('treesitter-context').go_to_context(vim.v.count1)
    return ''
end, { expr = true, silent = true, desc = 'Context: jump to enclosing scope' })
