local map = require('plugins.util').fn_map
local make = require('make')

make.setup({
    make_command = 'make',
    split_size = 10,
    auto_close_on_success = false,
})

-- <leader>M mirrors <leader>m (CMake) for Make / Autotools / Kbuild projects.
map('<leader>Mg', make.configure,          'Make: configure (autotools / kconfig)')
map('<leader>Mb', make.build,              'Make: build target')
map('<leader>MB', make.select_target,      'Make: select target')
map('<leader>Mf', make.build_current_file, 'Make: build current file (.o)')
map('<leader>Mr', make.run_custom,         'Make: run custom args/target')
map('<leader>Mt', make.test,               'Make: test (check / kselftest)')
map('<leader>Mi', function() make.install(false) end, 'Make: install')
map('<leader>MI', function() make.install(true)  end, 'Make: install with PREFIX/DESTDIR')
map('<leader>MC', make.clean,              'Make: clean')
map('<leader>Mc', make.settings,           'Make: settings (jobs/dir/vars/configure)')
map('<leader>Ms', make.stop,               'Make: stop running job')
map('<leader>Mo', make.open_output,        'Make: open output panel')
map('<leader>Mx', make.close,              'Make: close output and quickfix')

vim.api.nvim_create_autocmd('VimLeavePre', {
    callback = function()
        if make.is_running() then make.stop() end
    end,
})
