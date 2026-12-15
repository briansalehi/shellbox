-- vim.pack has no build step, so plugins that run a Node process get their `npm install` here, on
-- install and after every update (:h vim.pack-events). Register a plugin before its vim.pack.add so
-- that the very first install triggers it too.
return function(name)
    local running = false

    local function npm_install(path)
        if running then return end
        if vim.fn.executable('npm') == 0 then
            vim.notify(name .. ': npm not found, node dependencies not installed', vim.log.levels.WARN)
            return
        end
        running = true
        vim.system({ 'npm', 'install' }, { cwd = path }, function(res)
            running = false
            vim.schedule(function()
                if res.code == 0 then
                    vim.notify(name .. ': node dependencies installed', vim.log.levels.INFO)
                else
                    vim.notify(name .. ': npm install failed\n' .. (res.stderr or ''), vim.log.levels.ERROR)
                end
            end)
        end)
    end

    local group = vim.api.nvim_create_augroup('NpmBuild-' .. name, { clear = true })

    vim.api.nvim_create_autocmd('PackChanged', {
        group = group,
        callback = function(ev)
            local d = ev.data
            if d.spec.name ~= name then return end
            if d.kind ~= 'install' and d.kind ~= 'update' then return end
            npm_install(d.path)
        end,
    })

    -- the hook above fires once, so an npm install that failed or was cut short is retried at
    -- startup; npm writes .package-lock.json last, so its absence also marks a partial install
    vim.api.nvim_create_autocmd('VimEnter', {
        group = group,
        callback = function()
            local ok, got = pcall(vim.pack.get, { name }, { info = false })
            if not ok or not got[1] then return end
            if not vim.uv.fs_stat(got[1].path .. '/node_modules/.package-lock.json') then
                npm_install(got[1].path)
            end
        end,
    })
end
