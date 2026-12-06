-- scratchmath renders through a Node process (MathJax), and vim.pack has no build step, so
-- `npm install` runs here on install and after every update (:h vim.pack-events). This is
-- registered before vim.pack.add so that the very first install triggers it too.
vim.api.nvim_create_autocmd('PackChanged', {
    group = vim.api.nvim_create_augroup('ScratchmathBuild', { clear = true }),
    callback = function(ev)
        local d = ev.data
        if d.spec.name ~= 'scratchmath' then return end
        if d.kind ~= 'install' and d.kind ~= 'update' then return end
        vim.system({ 'npm', 'install' }, { cwd = d.path }, function(res)
            vim.schedule(function()
                if res.code == 0 then
                    vim.notify('scratchmath: node dependencies installed', vim.log.levels.INFO)
                else
                    vim.notify('scratchmath: npm install failed\n' .. (res.stderr or ''),
                        vim.log.levels.ERROR)
                end
            end)
        end)
    end,
})

