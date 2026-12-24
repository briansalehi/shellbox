-- Async Make / Autotools / Kbuild runner with live output, quickfix parsing,
-- interactive terminal fallback (menuconfig, nconfig, ...), and per-project
-- state (target, jobs, variables, build dir, configure args), saved outside the
-- project in stdpath('state').

local M = {}

local make_job = nil
local make_buf = nil
local make_term = false
local last_qf_title = nil
local output_lines = {}
local follow_tail = true
local states = {}

local default_opts = {
    make_command = 'make',
    split_size = 10,
    auto_close_on_success = false,
}

M.opts = vim.deepcopy(default_opts)

function M.setup(opts)
    M.opts = vim.tbl_deep_extend('force', vim.deepcopy(default_opts), opts or {})
end

-- Interactive targets need a real TTY (curses/GUI menus) rather than quickfix.
local interactive_targets = {
    config = true,
    menuconfig = true,
    nconfig = true,
    xconfig = true,
    gconfig = true,
    oldconfig = true,
    localmodconfig = true,
    localyesconfig = true,
    randconfig = true,
    syncconfig = true,
}

local kbuild_targets = {
    'all', 'vmlinux', 'bzImage', 'modules', 'modules_install', 'dtbs',
    'headers', 'compile_commands.json',
    'menuconfig', 'nconfig', 'defconfig', 'alldefconfig', 'olddefconfig', 'oldconfig',
    'clean', 'mrproper', 'distclean',
}

local autotools_targets = {
    'all', 'check', 'install', 'uninstall',
    'clean', 'mostlyclean', 'distclean', 'maintainer-clean',
    'dist', 'distcheck',
}

local function exists(path)
    return vim.fn.filereadable(path) == 1
end

local function is_dir(path)
    return vim.fn.isdirectory(path) == 1
end

local function default_jobs()
    local ok, n = pcall(vim.uv.available_parallelism)
    if ok and n and n > 0 then return n end
    return 1
end

local function find_makefile(dir)
    for _, name in ipairs({ 'GNUmakefile', 'makefile', 'Makefile' }) do
        local p = dir .. '/' .. name
        if exists(p) then return p end
    end
    return nil
end

-- Walk upward from cwd to locate a project root (Makefile / configure / Kbuild).
function M.project_root()
    local cwd = vim.fn.getcwd()
    local dir = cwd
    while dir and dir ~= '' do
        if find_makefile(dir)
            or exists(dir .. '/configure')
            or exists(dir .. '/configure.ac')
            or exists(dir .. '/autogen.sh')
            or exists(dir .. '/Kbuild')
        then
            return dir
        end
        local parent = vim.fn.fnamemodify(dir, ':h')
        if parent == dir then break end
        dir = parent
    end
    return cwd
end

function M.project_kind(root)
    root = root or M.project_root()
    if exists(root .. '/Kconfig') and (exists(root .. '/MAINTAINERS') or is_dir(root .. '/arch')) then
        return 'kbuild'
    end
    if exists(root .. '/configure.ac') or exists(root .. '/configure.in') or exists(root .. '/autogen.sh') or exists(root .. '/configure') then
        return 'autotools'
    end
    if find_makefile(root) then
        return 'make'
    end
    return nil
end

local function state_file()
    return vim.fn.stdpath('state') .. '/make-projects.json'
end

-- Saved settings of every project, keyed by project root.
local function read_saved()
    if not exists(state_file()) then return {} end
    local ok, data = pcall(function()
        return vim.json.decode(table.concat(vim.fn.readfile(state_file()), '\n'))
    end)
    return (ok and type(data) == 'table') and data or {}
end

-- Re-reads the file first, so another nvim's changes to other projects survive.
local function save_state(root)
    local data = read_saved()
    data[root] = states[root]
    vim.fn.mkdir(vim.fn.stdpath('state'), 'p')
    local tmp = state_file() .. '.' .. vim.fn.getpid()
    vim.fn.writefile({ vim.json.encode(data) }, tmp)
    vim.uv.fs_rename(tmp, state_file())
end

function M.state(root)
    root = root or M.project_root()
    if not states[root] then
        local defaults = {
            dir = root,
            target = nil,
            jobs = default_jobs(),
            vars = '',
            configure_args = '',
            last_cmd = nil,
            last_install = 'PREFIX=' .. vim.fn.expand('~/.local'),
        }
        states[root] = vim.tbl_extend('force', defaults, read_saved()[root] or {})
    end
    return states[root]
end

local function split_args(str)
    if not str or vim.trim(str) == '' then return {} end
    return vim.fn.split(vim.trim(str), [[\s\+]])
end

local function is_interactive(args)
    for _, arg in ipairs(args) do
        if interactive_targets[arg] then return true end
    end
    return false
end

local function normalize_dir(path, root)
    if not path or vim.trim(path) == '' then
        return root
    end
    local p = vim.fn.expand(vim.trim(path))
    if not vim.startswith(p, '/') then
        p = root .. '/' .. p
    end
    p = vim.fn.fnamemodify(p, ':p')
    if #p > 1 then
        p = p:gsub('/+$', '')
    end
    return p
end

local function has_make_var(vars, name)
    for _, v in ipairs(vars) do
        if v:match('^' .. name .. '=') then return true end
    end
    return false
end

local function build_make_argv(root, extra_args)
    local st = M.state(root)
    local argv = { M.opts.make_command }
    local vars = split_args(st.vars)
    local norm_root = normalize_dir(root, root)
    local norm_dir = normalize_dir(st.dir, norm_root)
    if st.jobs and st.jobs > 1 then
        table.insert(argv, '-j' .. tostring(st.jobs))
    end
    if norm_dir ~= norm_root then
        if M.project_kind(root) == 'kbuild' then
            -- Kbuild out-of-tree builds take O=<dir> from the source root
            -- rather than -C <dir> (which only works after Makefile exists).
            if not has_make_var(vars, 'O') then
                table.insert(argv, 'O=' .. norm_dir)
            end
        else
            table.insert(argv, '-C')
            table.insert(argv, norm_dir)
        end
    end
    for _, v in ipairs(vars) do
        table.insert(argv, v)
    end
    for _, a in ipairs(extra_args or {}) do
        table.insert(argv, a)
    end
    return argv
end

-- Parse explicit rule names from the Makefile without running `make -qp`
-- (which can be slow or fail on an unconfigured kernel tree).
local function parse_makefile_targets(root)
    local st = M.state(root)
    local mf = find_makefile(st.dir) or find_makefile(root)
    if not mf then return {} end

    local seen, out = {}, {}
    local lines = vim.fn.readfile(mf)
    for _, line in ipairs(lines) do
        if not line:match('^%s') and not line:match('^#') then
            local target = line:match('^([A-Za-z0-9_./%-]+)%s*:[^=]?')
            if target and not target:match('^%.') and not target:match('%%') then
                if not seen[target] then
                    seen[target] = true
                    table.insert(out, target)
                end
            end
        end
    end
    table.sort(out)
    return out
end

function M.list_targets(root)
    root = root or M.project_root()
    local kind = M.project_kind(root)
    local seen, out = {}, {}
    local function add(t)
        if t and t ~= '' and not seen[t] then
            seen[t] = true
            table.insert(out, t)
        end
    end

    if kind == 'kbuild' then
        for _, t in ipairs(kbuild_targets) do add(t) end
    elseif kind == 'autotools' then
        for _, t in ipairs(autotools_targets) do add(t) end
    end
    for _, t in ipairs(parse_makefile_targets(root)) do add(t) end
    return out
end

local function is_make_qf()
    local info = vim.fn.getqflist({ title = 0 })
    return last_qf_title ~= nil and info.title == last_qf_title
end

local function find_buf_win(buf)
    if not buf or not vim.api.nvim_buf_is_valid(buf) then return nil end
    for _, win in ipairs(vim.api.nvim_list_wins()) do
        if vim.api.nvim_win_get_buf(win) == buf then return win end
    end
    return nil
end

local function ensure_output_buf()
    if make_buf and vim.api.nvim_buf_is_valid(make_buf) and not make_term then
        return make_buf
    end
    make_term = false
    make_buf = vim.api.nvim_create_buf(false, true)
    vim.bo[make_buf].buftype = 'nofile'
    vim.bo[make_buf].bufhidden = 'hide'
    vim.bo[make_buf].swapfile = false
    vim.bo[make_buf].filetype = 'make-output'
    vim.api.nvim_buf_set_name(make_buf, 'make://output')
    return make_buf
end

local function open_output_win(buf, focus)
    local win = find_buf_win(buf)
    if not win then
        local prev = vim.api.nvim_get_current_win()
        vim.cmd('botright ' .. tostring(M.opts.split_size) .. 'new')
        win = vim.api.nvim_get_current_win()
        vim.api.nvim_win_set_buf(win, buf)
        vim.wo[win].number = false
        vim.wo[win].relativenumber = false
        vim.wo[win].signcolumn = 'no'
        if not focus and vim.api.nvim_win_is_valid(prev) then
            vim.api.nvim_set_current_win(prev)
        end
    elseif focus then
        vim.api.nvim_set_current_win(win)
    end
    return win
end

local function append_output(data)
    if not data or #data == 0 then return end
    if not make_buf or not vim.api.nvim_buf_is_valid(make_buf) or make_term then return end

    local lines = {}
    for i, chunk in ipairs(data) do
        if i == 1 and #output_lines > 0 then
            output_lines[#output_lines] = output_lines[#output_lines] .. chunk
        else
            -- keep a trailing '': it means the last line ended, so the next
            -- batch starts on a new line (:h channel-lines)
            table.insert(output_lines, chunk)
        end
        table.insert(lines, chunk)
    end

    local win = find_buf_win(make_buf)
    if win then
        local line_count = vim.api.nvim_buf_line_count(make_buf)
        local cursor = vim.api.nvim_win_get_cursor(win)[1]
        follow_tail = cursor >= line_count
    end

    vim.bo[make_buf].modifiable = true
    vim.api.nvim_buf_set_lines(make_buf, 0, -1, false, output_lines)
    vim.bo[make_buf].modifiable = false

    if win and follow_tail then
        vim.api.nvim_win_set_cursor(win, { #output_lines, 0 })
    end
end

function M.is_running()
    return make_job ~= nil and vim.fn.jobwait({ make_job }, 0)[1] == -1
end

function M.stop()
    if not M.is_running() then
        vim.notify('Make: no job running', vim.log.levels.INFO)
        return false
    end
    vim.fn.jobstop(make_job)
    make_job = nil
    vim.notify('Make: stopped', vim.log.levels.WARN)
    return true
end

function M.open_output()
    if not make_buf or not vim.api.nvim_buf_is_valid(make_buf) then
        vim.notify('Make: no output yet', vim.log.levels.INFO)
        return
    end
    open_output_win(make_buf, true)
end

function M.close()
    local win = find_buf_win(make_buf)
    if win then vim.api.nvim_win_close(win, true) end
    if is_make_qf() then vim.cmd('cclose') end
end

local function run_term(argv, cwd, label)
    if M.is_running() then
        vim.notify('Make: a job is already running (stop it with <leader>Ms)', vim.log.levels.WARN)
        return
    end
    if make_buf and vim.api.nvim_buf_is_valid(make_buf) then
        pcall(vim.api.nvim_buf_delete, make_buf, { force = true })
    end
    make_term = true
    vim.cmd('botright new')
    make_buf = vim.api.nvim_get_current_buf()
    make_job = vim.fn.jobstart(argv, {
        term = true,
        cwd = cwd,
        on_exit = function(_, code)
            make_job = nil
            vim.schedule(function()
                if code == 0 then
                    vim.notify(label .. ' finished', vim.log.levels.INFO)
                    if make_buf and vim.api.nvim_buf_is_valid(make_buf) then
                        local w = find_buf_win(make_buf)
                        if w then vim.api.nvim_win_close(w, true) end
                        pcall(vim.api.nvim_buf_delete, make_buf, { force = true })
                    end
                    make_buf = nil
                else
                    vim.notify(label .. ' exited with code ' .. code, vim.log.levels.ERROR)
                end
            end)
        end,
    })
    vim.keymap.set('t', '<leader>Ms', M.stop, { buffer = make_buf, desc = 'Make: stop running job' })
    for _, d in ipairs({ 'h', 'j', 'k', 'l' }) do
        vim.keymap.set('t', '<C-' .. d .. '>', [[<C-\><C-n><C-w>]] .. d,
            { buffer = make_buf, desc = 'Window: move ' .. d })
    end
    vim.cmd('startinsert')
end

-- Execute an arbitrary command (argv) asynchronously, streaming to the output
-- buffer and populating quickfix on exit.
function M.run_cmd(argv, opts)
    opts = opts or {}
    if M.is_running() then
        vim.notify('Make: a job is already running (stop it with <leader>Ms)', vim.log.levels.WARN)
        return
    end
    local root = opts.cwd or M.project_root()
    local label = opts.label or ('Make: ' .. table.concat(argv, ' '))

    if opts.interactive then
        run_term(argv, root, label)
        return
    end

    local buf = ensure_output_buf()
    output_lines = { '$ ' .. table.concat(argv, ' '), '' }
    follow_tail = true
    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, output_lines)
    vim.bo[buf].modifiable = false
    open_output_win(buf, false)

    make_job = vim.fn.jobstart(argv, {
        cwd = root,
        stdout_buffered = false,
        stderr_buffered = false,
        on_stdout = function(_, data) vim.schedule(function() append_output(data) end) end,
        on_stderr = function(_, data) vim.schedule(function() append_output(data) end) end,
        on_exit = function(_, code)
            make_job = nil
            vim.schedule(function()
                if output_lines[#output_lines] == '' then table.remove(output_lines) end
                last_qf_title = label .. (code == 0 and '' or (' (exit ' .. code .. ')'))
                vim.fn.setqflist({}, 'r', {
                    title = last_qf_title,
                    lines = output_lines,
                    efm = vim.o.errorformat,
                })
                if code == 0 then
                    vim.notify(label .. ' succeeded', vim.log.levels.INFO)
                    if M.opts.auto_close_on_success then
                        local w = find_buf_win(make_buf)
                        if w then pcall(vim.api.nvim_win_close, w, true) end
                    end
                else
                    vim.notify(label .. ' failed (exit ' .. code .. ')', vim.log.levels.ERROR)
                    vim.cmd('copen')
                end
            end)
        end,
    })
end

function M.run_make(extra_args, opts)
    opts = opts or {}
    local root = M.project_root()
    local argv = build_make_argv(root, extra_args)
    local interactive = opts.interactive
    if interactive == nil then
        interactive = is_interactive(extra_args or {})
    end
    M.run_cmd(argv, {
        cwd = root,
        label = opts.label or ('Make: ' .. table.concat(argv, ' ')),
        interactive = interactive,
    })
end

function M.build()
    local root = M.project_root()
    local st = M.state(root)
    local args = st.target and { st.target } or {}
    M.run_make(args)
end

function M.build_current_file()
    local root = M.project_root()
    local file = vim.api.nvim_buf_get_name(0)
    if file == '' then
        vim.notify('Make: no file in current buffer', vim.log.levels.WARN)
        return
    end
    local rel = vim.fn.fnamemodify(file, ':p')
    if vim.startswith(rel, root .. '/') then
        rel = rel:sub(#root + 2)
    else
        rel = vim.fn.fnamemodify(file, ':.')
    end
    if not rel:match('%.c$') and not rel:match('%.cc$') and not rel:match('%.cpp$') and not rel:match('%.S$') then
        vim.notify('Make: current file is not a C/C++/asm source: ' .. rel, vim.log.levels.WARN)
        return
    end
    local obj = rel:gsub('%.[^.]+$', '.o')
    M.run_make({ obj }, { label = 'Make: ' .. obj })
end

function M.select_target()
    local root = M.project_root()
    local st = M.state(root)
    local targets = M.list_targets(root)
    table.insert(targets, 1, '(default)')
    table.insert(targets, 'Custom...')
    vim.ui.select(targets, {
        prompt = 'Make target (current: ' .. (st.target or 'default') .. '):',
    }, function(choice)
        if not choice then return end
        if choice == '(default)' then
            st.target = nil
            save_state(root)
            vim.notify('Make: target reset to default')
        elseif choice == 'Custom...' then
            vim.ui.input({ prompt = 'Make target: ', default = st.target or '' }, function(input)
                if input and vim.trim(input) ~= '' then
                    st.target = vim.trim(input)
                    save_state(root)
                    vim.notify('Make: target = ' .. st.target)
                end
            end)
        else
            st.target = choice
            save_state(root)
            vim.notify('Make: target = ' .. st.target)
        end
    end)
end

function M.configure()
    local root = M.project_root()
    local st = M.state(root)
    local kind = M.project_kind(root)

    if kind == 'kbuild' then
        local choices = { 'menuconfig', 'nconfig', 'defconfig', 'alldefconfig', 'olddefconfig', 'oldconfig', 'localmodconfig', 'Custom...' }
        vim.ui.select(choices, { prompt = 'Kernel config target:' }, function(choice)
            if not choice then return end
            if choice == 'Custom...' then
                vim.ui.input({ prompt = 'Config target: ' }, function(input)
                    if input and vim.trim(input) ~= '' then M.run_make({ vim.trim(input) }) end
                end)
            else
                M.run_make({ choice })
            end
        end)
        return
    end

    if kind == 'autotools' then
        local choices = {}
        if exists(root .. '/configure') then
            table.insert(choices, './configure ' .. (st.configure_args ~= '' and st.configure_args or ''))
        end
        if exists(root .. '/autogen.sh') then
            table.insert(choices, './autogen.sh')
        end
        if exists(root .. '/configure.ac') or exists(root .. '/configure.in') then
            table.insert(choices, 'autoreconf -fi')
        end
        table.insert(choices, 'Custom command...')
        vim.ui.select(choices, { prompt = 'Autotools configure step:' }, function(choice)
            if not choice then return end
            if choice == 'Custom command...' then
                vim.ui.input({ prompt = 'Configure command: ', default = './configure ' .. st.configure_args }, function(input)
                    if input and vim.trim(input) ~= '' then
                        M.run_cmd(split_args(input), { cwd = st.dir, label = input })
                    end
                end)
            elseif choice:match('^%./configure') then
                local argv = { root .. '/configure' }
                for _, a in ipairs(split_args(st.configure_args)) do table.insert(argv, a) end
                M.run_cmd(argv, { cwd = st.dir, label = 'configure ' .. st.configure_args })
            else
                M.run_cmd(split_args(choice), { cwd = root, label = choice })
            end
        end)
        return
    end

    vim.ui.input({ prompt = 'Configure command: ', default = './configure ' .. st.configure_args }, function(input)
        if input and vim.trim(input) ~= '' then
            M.run_cmd(split_args(input), { cwd = st.dir, label = input })
        end
    end)
end

function M.test()
    local root = M.project_root()
    local kind = M.project_kind(root)
    local target = (kind == 'kbuild') and 'kselftest' or 'check'
    M.run_make({ target })
end

function M.install(with_prompt)
    local root = M.project_root()
    local st = M.state(root)
    if not with_prompt then
        M.run_make({ 'install' })
        return
    end
    vim.ui.input({
        prompt = 'Install args (e.g. DESTDIR=/tmp/stage or PREFIX=~/.local): ',
        default = st.last_install,
    }, function(input)
        if not input or vim.trim(input) == '' then return end
        st.last_install = input
        save_state(root)
        local args = split_args(input)
        table.insert(args, 'install')
        M.run_make(args)
    end)
end

function M.clean()
    local root = M.project_root()
    local kind = M.project_kind(root)
    local choices = kind == 'kbuild'
        and { 'clean', 'mrproper', 'distclean' }
        or { 'clean', 'mostlyclean', 'distclean', 'maintainer-clean' }
    vim.ui.select(choices, { prompt = 'Make clean target:' }, function(choice)
        if choice then M.run_make({ choice }) end
    end)
end

function M.run_custom()
    local root = M.project_root()
    local st = M.state(root)
    vim.ui.input({
        prompt = 'Make args: ',
        default = st.last_cmd or (st.target or ''),
    }, function(input)
        if not input then return end
        st.last_cmd = input
        save_state(root)
        M.run_make(split_args(input))
    end)
end

function M.settings()
    local root = M.project_root()
    local st = M.state(root)
    local kind = M.project_kind(root)
    local dir_flag = kind == 'kbuild' and 'O=' or '-C'
    local items = {
        { key = 'jobs',           label = 'Jobs (-j): ' .. tostring(st.jobs) },
        { key = 'dir',            label = 'Build/working dir (' .. dir_flag .. '): ' .. st.dir },
        { key = 'vars',           label = 'Make vars/flags: ' .. (st.vars ~= '' and st.vars or '(none)') },
        { key = 'configure_args', label = './configure args: ' .. (st.configure_args ~= '' and st.configure_args or '(none)') },
        { key = 'target',         label = 'Target: ' .. (st.target or '(default)') },
    }
    vim.ui.select(items, {
        prompt = 'Make settings (' .. (kind or 'unknown') .. '):',
        format_item = function(item) return item.label end,
    }, function(item)
        if not item then return end
        if item.key == 'jobs' then
            vim.ui.input({ prompt = 'Parallel jobs (-j): ', default = tostring(st.jobs) }, function(val)
                local n = tonumber(val)
                if n and n >= 1 then
                    st.jobs = math.floor(n)
                    save_state(root)
                end
            end)
        elseif item.key == 'dir' then
            vim.ui.input({
                prompt = 'Build/working dir (' .. dir_flag .. ', empty to reset): ',
                default = st.dir,
                completion = 'dir',
            }, function(val)
                if val == nil then return end
                st.dir = normalize_dir(val, root)
                save_state(root)
                vim.notify('Make: dir = ' .. st.dir)
            end)
        elseif item.key == 'vars' then
            vim.ui.input({ prompt = 'Make vars/flags (e.g. ARCH=arm64 CC=clang V=1): ', default = st.vars }, function(val)
                if val then
                    st.vars = vim.trim(val)
                    save_state(root)
                end
            end)
        elseif item.key == 'configure_args' then
            vim.ui.input({ prompt = './configure args: ', default = st.configure_args }, function(val)
                if val then
                    st.configure_args = vim.trim(val)
                    save_state(root)
                end
            end)
        elseif item.key == 'target' then
            M.select_target()
        end
    end)
end

return M
