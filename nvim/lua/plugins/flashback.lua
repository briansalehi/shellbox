-- Follows the newest vX.Y.Z tag. The repository is on fserver, so a machine that cannot reach it
-- starts without the plugin instead of failing. Must precede plugins.ui, where lualine looks for
-- the extension the plugin ships.
require('npm-build')('flashback.nvim')

local installed, err = pcall(vim.pack.add, {
    { src = 'fserver:projects/flashback.nvim', version = vim.version.range('*') },
})
if not installed then
    vim.notify('flashback.nvim is not available: ' .. tostring(err), vim.log.levels.WARN)
else
    local util = require('plugins.util')
    local map = util.cmd_map

    -- The plugin loads the next card after every commit, and stopping never commits. This does both:
    -- it records the card and stops once the server has it. A card that was not recorded stays open.
    local function commit_and_stop()
        local flashback = require('flashback')

        local function stop()
            if not flashback.info() then return end
            -- stop_practice() reports that the card on screen was not recorded, but that is the next one
            local notify = vim.notify
            vim.notify = function() end
            local ok, failure = pcall(flashback.stop_practice)
            vim.notify = notify
            if not ok then error(failure) end
            vim.notify('Flashback: practice stopped')
        end

        local function blocked() return (flashback.info() or {}).blocked end

        -- already recorded, only the next topic is missing
        if blocked() == 'next topic not loaded, try again' then return stop() end

        flashback.next_card()
        -- nothing is being saved: the card was hidden, not loaded, or waits for a version
        if blocked() ~= 'saving' then return end

        vim.api.nvim_create_autocmd('User', {
            group = vim.api.nvim_create_augroup('flashback-commit-and-stop', { clear = true }),
            pattern = 'FlashbackChanged',
            callback = function()
                local reason = blocked()
                if reason == 'saving' then return end
                if reason ~= 'not recorded, try again' then vim.schedule(stop) end
                return true -- one commit, one stop
            end,
        })
    end

    map('<leader>wb', 'FlashbackBeginPractice',  'Begin practice')
    map('<leader>wn', 'FlashbackNextCard',       'Commit card, show next')
    util.fn_map('<leader>wc', commit_and_stop,   'Commit card, stop practice')
    map('<leader>wt', 'FlashbackTogglePractice', 'Toggle card')
    map('<leader>ws', 'FlashbackStopPractice',   'Stop practice')
    map('<leader>wo', 'FlashbackOpenCard',       'Open card in browser')
    map('<leader>wl', 'FlashbackLogin',          'Sign in')
    map('<leader>wL', 'FlashbackLogout',         'Sign out')
end

return { installed = installed }
