local stl_escape = require('lualine.utils.utils').stl_escape

-- every vim.notify message becomes a popup instead of a command line message
local notify = require('notify')

-- break a line at spaces to fit width; a word longer than that, usually a path,
-- is split where it has to be
local function wrap(line, width)
    local out = {}
    while vim.fn.strdisplaywidth(line) > width do
        local count = width
        while count > 1 and vim.fn.strdisplaywidth(vim.fn.strcharpart(line, 0, count)) > width do
            count = count - 1
        end
        local head = vim.fn.strcharpart(line, 0, count)
        if not line:sub(#head + 1):match('^%s') then
            head = head:match('^(.*%S)%s') or head
        end
        table.insert(out, head)
        line = line:sub(#head + 1):gsub('^%s+', '')
    end
    table.insert(out, line)
    return out
end

notify.setup({
    timeout = 8000, -- ms, the default is 5000
    -- keep popups out of window navigation (<C-w>w, <C-w>p, mouse clicks), so
    -- moving between windows never lands the cursor on a notification
    on_open = function(win)
        vim.api.nvim_win_set_config(win, { focusable = false })
    end,
    -- the default look, wrapped to half the screen. The wrapped-* renderers that
    -- ship with the plugin cut by bytes, through words and multibyte characters.
    render = function(bufnr, notif, highlights, config)
        local width = math.min(math.max(math.floor(vim.o.columns / 2), 50), vim.o.columns - 4)
        local message = {}
        for _, line in ipairs(notif.message) do vim.list_extend(message, wrap(line, width)) end
        local wrapped = setmetatable({ message = message }, { __index = notif })
        require('notify.render').default(bufnr, wrapped, highlights, config)
    end,
})
vim.notify = notify

-- errors stay until dismissed. Wrapped on the module rather than on vim.notify,
-- because cmake-tools calls the module directly and passes its own timeout.
local show = notify.notify
notify.notify = function(message, level, opts)
    if level == vim.log.levels.ERROR or (type(level) == 'string' and level:lower() == 'error') then
        opts = vim.tbl_extend('force', opts or {}, { timeout = false })
    end
    return show(message, level, opts)
end
vim.keymap.set('n', '<leader>n', function() notify.dismiss({}) end,
    { desc = 'Notifications: dismiss' })

-- cwd-relative path of an ordinary file buffer; nil for terminals, quickfix,
-- help and unnamed buffers, which the windows component names itself.
local function window_path(bufnr)
    if vim.bo[bufnr].buftype ~= '' then
        return nil
    end
    local file = vim.api.nvim_buf_get_name(bufnr)
    if file == '' then
        return nil
    end
    return vim.fn.fnamemodify(file, ':.')
end

-- do the full paths of every window in the tab still fit? Budgeted against the
-- same two thirds of the screen the component keeps for itself before it starts
-- dropping windows, plus the icon, padding and separator each one costs.
local function window_paths_fit()
    local width = 0
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        local path = window_path(vim.api.nvim_win_get_buf(win))
        if path then
            width = width + vim.fn.strchars(path) + 5
        end
    end
    return width <= math.floor(2 * vim.o.columns / 3)
end

-- lualine
require('lualine').setup({
    options = {
        theme = 'auto',
        -- powerline separators, rounded to match the float and split borders.
        -- 'left'/'right' name the half of the statusline, not the direction the
        -- glyph points: sections on the left trail a right-bulging cap, ones on
        -- the right lead with a left-bulging one. Needs the nerd font that the
        -- diagnostic signs and devicons already rely on.
        component_separators = { left = '\u{e0b1}', right = '\u{e0b3}' },
        section_separators   = { left = '\u{e0b4}', right = '\u{e0b6}' },
    },
    sections = {
        lualine_a = { 'mode' },
        lualine_b = { 'branch', 'diff', 'diagnostics' },
        -- the global statusline can only ever name the active window, so list
        -- every window in the tab instead of the current filename: which files
        -- are open and which one has focus, without spending a winbar line per
        -- window. floats and the quickfix are excluded by the component.
        -- name each window by its path relative to the cwd, so two files with
        -- the same basename stay apart. Full paths while they fit; past that
        -- every window falls back to the component's own shortened form
        -- (lua/plugins/ui.lua -> l/p/ui.lua), which is what
        -- show_filename_only = false renders.
        lualine_c = {
            {
                'windows',
                show_filename_only = false,
                symbols = { alternate_file = '' },
                fmt = function(name, window)
                    if not window_paths_fit() then
                        return name
                    end
                    local path = window_path(window.bufnr)
                    return path and stl_escape(path) or name
                end,
            },
        },
        lualine_x = {
            -- reminder of a flashback practice while another window has focus
            function()
                return package.loaded.flashback and stl_escape(require('flashback').status() or '') or ''
            end,
            'encoding',
            'fileformat',
            'filetype',
        },
        lualine_y = { 'progress' },
        lualine_z = { 'location' },
    },
    -- the whole bar describes the flashback card while it has focus
    extensions = require('plugins.flashback').installed and { 'flashback' } or {},
    -- take over the tabline (showtabline = 2 keeps it drawn) from nvim's
    -- default, which always abbreviates directories (l/p/ui.lua) and turns
    -- agent://claude/shellbox into a//c/shellbox. Name each tab by its current
    -- buffer's full cwd-relative path; tab_max_length = 0 disables lualine's
    -- own abbreviation. lualine names every terminal after $SHELL, so agent
    -- terminals fall back to their agent:// buffer name instead.
    tabline = {
        lualine_a = {
            {
                'tabs',
                mode = 1,
                path = 1,
                tab_max_length = 0,
                fmt = function(name, tab)
                    if tab.buftype == 'terminal' and not vim.startswith(tab.file, 'term://') then
                        return tab.file
                    end
                    return name
                end,
            },
        },
    },
})

-- which-key: group labels
local wk = require('which-key')
wk.setup({ delay = 1000 })
wk.add({
    { '<leader>f', group = 'find' },
    { '<leader>e', group = 'oil' },
    { '<leader>m', group = 'cmake' },
    { '<leader>M', group = 'make' },
    { '<leader>mp', group = 'preset' },
    { '<leader>mt', group = 'ctest' },
    { '<leader>g', group = 'git' },
    { '<leader>h', group = 'harpoon' },
    { '<leader>d', group = 'debug' },
    { '<leader>l', group = 'lsp' },
    { '<leader>u', group = 'format' },
    { '<leader>a',  group = 'agents' },
    { '<leader>ac', group = 'claude' },
    { '<leader>ao', group = 'opencode' },
    { '<leader>au', group = 'cursor' },
    { '<leader>ag', group = 'antigravity' },
    { '<leader>r', group = 'refactor' },
    { '<leader>x', group = 'trouble' },
    { '<leader>q', group = 'quickfix' },
    { '<leader>v', group = 'valgrind' },
    { '<leader>vm', group = 'memcheck' },
    { '<leader>t', group = 'math (scratchmath)', mode = { 'n', 'x' } },
})
if require('plugins.flashback').installed then
    wk.add({ { '<leader>w', group = 'flashback' } })
end
