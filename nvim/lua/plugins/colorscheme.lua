-- ayu
require('ayu').setup({
    mirage = false, -- Set to `true` to use `mirage` variant instead of `dark` for dark background.
    terminal = true, -- Set to `false` to let terminal manage its own colors.
    overrides = {
        LineNr = { fg = '#7A3030' },
        -- ayu draws split separators in black on a near-black background, so
        -- splits had no visible edge; match FloatBorder's grey instead
        WinSeparator = { fg = '#636A72' },
        -- warm code colors with functions as the one cool accent: functions
        -- ayu's blue, types coral red, namespaces/modules amber, fields tan;
        -- keywords stay ayu's orange
        Function = { fg = '#59C2FF' },
        Type = { fg = '#F07178' },
        ['@module'] = { fg = '#FFB454' },
        ['@lsp.type.namespace'] = { fg = '#FFB454' },
        ['@type.builtin'] = { link = '@type' },
        -- ayu links clangd's struct token to fields, color it as a type
        ['@lsp.type.struct'] = { link = '@type' },
        ['@variable.member'] = { fg = '#E6B673' },
        ['@property'] = { fg = '#E6B673' },
    }, -- A dictionary of group names, each associated with a dictionary of parameters (`bg`, `fg`, `sp` and `style`) and colors in hex.
})

vim.api.nvim_create_autocmd('ColorScheme', {
    callback = function() vim.g.terminal_color_8 = '#3a3f47' end,
})

-- ayu's dark background is #0B0E14, force pure black; every group that uses
-- the background reads colors.bg, so patching it after generation covers all
local ayu_colors = require('ayu.colors')
local ayu_generate = ayu_colors.generate
ayu_colors.generate = function(mirage)
    ayu_generate(mirage)
    ayu_colors.bg = '#000000'
end

vim.cmd('colorscheme ayu')
