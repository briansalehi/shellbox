-- Follows the newest vX.Y.Z tag. The repository is on fserver, so a machine that cannot reach it
-- starts without the plugin instead of failing. Must precede plugins.ui, where lualine looks for
-- the extension the plugin ships.
require('npm-build')('flashback.nvim')

local installed, err = pcall(vim.pack.add, {
    { src = 'fserver:projects/flashback.nvim', version = vim.version.range('*') },
})
if not installed then
    vim.notify('flashback.nvim is not available: ' .. tostring(err), vim.log.levels.WARN)
end

return { installed = installed }
