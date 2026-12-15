-- scratchmath - live preview of Typst and LaTeX math
-- A typst or tex buffer picks its own language; syntax is for every other buffer and the empty panes.
-- <Tab> in normal mode in the input pane switches between the two.
require('scratchmath').setup({
    syntax = 'latex',
    keymaps = {
        operator = '<leader>tm',
        line = '<leader>tt',
        visual = '<leader>tm',
        open = '<leader>to'
    }
})
