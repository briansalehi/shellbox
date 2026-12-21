-- Coding agents as plain terminal jobs.
--
-- One live terminal per (agent, project root) pair, so several agents can run side
-- by side in the same repository. Deliberately not a plugin wrapper: the whole
-- feature is a registry, a split and jobstart().

local M = {}

M.config = {}
M.agents = {}   -- name -> agent
M.order  = {}   -- declaration order, used by the pickers

local defaults = {
    agents   = {},
    -- orientation: 'horizontal' sizes by split_ratio of the lines,
    -- 'vertical' by width_ratio of the columns
    window   = { position = 'botright', orientation = 'horizontal',
                 split_ratio = 0.3, width_ratio = 0.3 },
    refresh  = { enable = true, notify = true },
    git_root = true,
    -- at the end of a turn, show the final reply from its top in normal mode, for
    -- agents with markers; toggled at runtime by toggle_pager()
    pager    = true,
}

-- the agent may still be drawing the end of its reply when the turn ends
local PIN_DELAY_MS = 100

-- long enough for an agent to see both sizes of redraw_by_resize()
local REDRAW_DELAY_MS = 50

local sessions = {}   -- key -> { agent, root, buf, job, argv }
local by_job   = {}   -- job id -> session; on_exit only receives the id

local function key_of(name, root)
    return name .. '@' .. root
end

local function alive(s)
    return s ~= nil
        and vim.api.nvim_buf_is_valid(s.buf)
        and vim.fn.jobwait({ s.job }, 0)[1] == -1   -- -1 = still running
end

-- Inside an agent terminal the git root of the buffer is meaningless, so keep the
-- root the session was started with.
local function project_root()
    local cur = vim.api.nvim_get_current_buf()
    for _, s in pairs(sessions) do
        if s.buf == cur then return s.root end
    end
    if not M.config.git_root then return vim.fn.getcwd() end
    return vim.fs.root(0, '.git') or vim.fn.getcwd()
end

--- window -------------------------------------------------------------------

local function apply_window_options(win)
    -- nvim's default TermOpen handler sets most of these, but a fresh split inherits
    -- the options of the window it was split from, so re-apply on every show
    -- no winfixheight here: it would make <C-w>= skip this window (:h winfixheight)
    local opts = { number = false, relativenumber = false, signcolumn = 'no' }
    for name, value in pairs(opts) do
        pcall(vim.api.nvim_set_option_value, name, value, { scope = 'local', win = win })
    end
end

local function size_window(win, vertical)
    local cfg = M.config.window
    if vertical then
        vim.api.nvim_win_set_width(win,
            math.max(20, math.floor(vim.o.columns * cfg.width_ratio)))
    else
        vim.api.nvim_win_set_height(win,
            math.max(5, math.floor(vim.o.lines * cfg.split_ratio)))
    end
end

local function open_split(buf)
    local cfg = M.config.window
    local vertical = cfg.orientation == 'vertical'
    vim.cmd(cfg.position .. (vertical and ' vsplit' or ' split'))
    local win = vim.api.nvim_get_current_win()
    size_window(win, vertical)
    if buf then vim.api.nvim_win_set_buf(win, buf) end
    apply_window_options(win)
    return win
end

local function visible_win(s)
    local tab = vim.api.nvim_get_current_tabpage()
    for _, w in ipairs(vim.fn.win_findbuf(s.buf)) do
        if vim.api.nvim_win_get_tabpage(w) == tab then return w end
    end
    return nil
end

local function is_last_window(win)
    return #vim.api.nvim_tabpage_list_wins(vim.api.nvim_win_get_tabpage(win)) <= 1
end

-- Deliberately not an autocmd. Nothing in this module runs startinsert on WinEnter
-- or BufEnter: leaving the terminal with <C-\><C-n>, scrolling back and switching
-- windows must not snap the view to the bottom on return.
local function enter_insert(win)
    vim.schedule(function()
        if vim.api.nvim_win_is_valid(win)
            and vim.api.nvim_get_current_win() == win
            and vim.bo[vim.api.nvim_win_get_buf(win)].buftype == 'terminal' then
            vim.cmd('startinsert')
        end
    end)
end

--- sessions -----------------------------------------------------------------

local function bufnr_named(name)
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_valid(b) and vim.api.nvim_buf_get_name(b) == name then
            return b
        end
    end
    return nil
end

-- The agent:// scheme keeps nvim from prefixing the cwd, and is not term://, which
-- mksession restores by re-running the command.
local function buffer_name(agent, root)
    local base = ('agent://%s/%s'):format(agent.name, vim.fn.fnamemodify(root, ':t'))
    local name, n = base, 1
    while true do
        local existing = bufnr_named(name)
        if not existing then return name end
        local owned = false
        for _, s in pairs(sessions) do
            if s.buf == existing then owned = true end
        end
        if not owned then
            -- stale buffer from an earlier exit: take the name back
            pcall(vim.api.nvim_buf_delete, existing, { force = true })
            return name
        end
        n = n + 1
        name = base .. '#' .. n
    end
end

-- Makes the agent repaint by shrinking its pty one column and putting it back.
-- The size is computed as nvim does it: the largest window showing the buffer.
local function redraw_by_resize(s)
    local width, height = 0, 0
    for _, win in ipairs(vim.fn.win_findbuf(s.buf)) do
        local info = vim.fn.getwininfo(win)[1]
        width  = math.max(width, info.width - info.textoff)
        height = math.max(height, info.height)
    end
    if width < 2 or not alive(s) then return end
    vim.fn.jobresize(s.job, width - 1, height)
    vim.defer_fn(function()
        if alive(s) then vim.fn.jobresize(s.job, width, height) end
    end, REDRAW_DELAY_MS)
end

local function setup_buffer_keymaps(s)
    -- over the global <M-r>, for agents that clear the conversation on ^L
    if s.agent.resize_redraw then
        vim.keymap.set({ 'n', 't' }, '<M-r>', function() redraw_by_resize(s) end,
            { buffer = s.buf, desc = 'Agent: redraw' })
    end
    for _, d in ipairs({ 'h', 'j', 'k', 'l' }) do
        vim.keymap.set('t', '<C-' .. d .. '>', [[<C-\><C-n><C-w>]] .. d,
            { buffer = s.buf, desc = 'Window: move ' .. d })
        -- G parks the cursor on the last line: an unfocused terminal window
        -- scrolls with new output only while its cursor sits there
        vim.keymap.set('t', '<M-' .. d .. '>', [[<C-\><C-n>G<C-w>]] .. d,
            { buffer = s.buf, desc = 'Window: move ' .. d .. ', keep following output' })
    end
    vim.keymap.set({ 'n', 't' }, '<leader>ah', function() M.hide(s.agent.name) end,
        { buffer = s.buf, desc = 'Agent: hide' })
    -- the built-in moves equalize the layout, so re-apply the configured size
    for key, vertical in pairs({ L = true, J = false }) do
        vim.keymap.set('n', '<C-w>' .. key, function()
            vim.cmd.wincmd(key)
            size_window(vim.api.nvim_get_current_win(), vertical)
        end, { buffer = s.buf, desc = 'Window: move to ' .. (vertical and 'right' or 'bottom') })
    end
    -- an agent on the alternate screen leaves no scrollback in the buffer, so
    -- normal-mode scrolling has to be forwarded to the agent as its own keys
    for lhs, bytes in pairs(s.agent.normal_keys or {}) do
        vim.keymap.set('n', lhs, function() vim.fn.chansend(s.job, bytes) end,
            { buffer = s.buf, desc = 'Agent: send ' .. lhs })
    end
end

local function build_argv(agent, extra, cmd)
    local argv = { cmd or agent.cmd }
    vim.list_extend(argv, agent.args or {})
    vim.list_extend(argv, extra or {})
    return argv
end

local function spawn(agent, root, extra, env, cmd)
    cmd = cmd or agent.cmd
    if vim.fn.executable(cmd) ~= 1 then
        vim.notify(("agents: '%s' is not in PATH"):format(cmd), vim.log.levels.ERROR)
        return nil
    end

    local argv = build_argv(agent, extra, cmd)
    local name = buffer_name(agent, root)
    local buf  = vim.api.nvim_create_buf(false, false)
    local win  = open_split(buf)   -- must be current: term attaches to the current buffer

    -- an argv list bypasses 'shell' entirely, so there is no quoting and no
    -- pushd/&&/popd wrapper: cwd does the work
    local job = vim.fn.jobstart(argv, {
        term    = true,
        cwd     = vim.fn.isdirectory(root) == 1 and root or nil,
        -- how a hook script running inside the agent names this session
        env     = vim.tbl_extend('force', agent.env or {}, env or {},
            { AGENT_NAME = agent.name, AGENT_ROOT = root }),
        on_exit = function(id, code) M._on_exit(id, code) end,
    })

    if job <= 0 then
        pcall(vim.api.nvim_win_close, win, true)
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
        vim.notify(("agents: failed to start '%s'"):format(cmd), vim.log.levels.ERROR)
        return nil
    end

    vim.bo[buf].bufhidden = 'hide'    -- survives window close, so it can be re-shown
    vim.bo[buf].buflisted = false     -- keeps it out of :ls and out of auto-session
    pcall(vim.api.nvim_buf_set_name, buf, name)

    local s = { agent = agent, root = root, buf = buf, job = job, argv = argv }
    sessions[key_of(agent.name, root)] = s
    by_job[job] = s

    setup_buffer_keymaps(s)
    apply_window_options(win)
    enter_insert(win)
    return s
end

local function reveal(s)
    local win = visible_win(s)
    if not win then
        -- a window in another tabpage: going there switches tabs, which is right
        win = vim.fn.win_findbuf(s.buf)[1]
    end
    if win then
        vim.api.nvim_set_current_win(win)
        apply_window_options(win)
    else
        win = open_split(s.buf)
    end
    enter_insert(win)
    return win
end

local function hide_session(s)
    for _, w in ipairs(vim.fn.win_findbuf(s.buf)) do
        if is_last_window(w) then
            vim.notify('agents: refusing to close the last window', vim.log.levels.WARN)
        else
            pcall(vim.api.nvim_win_close, w, false)
        end
    end
end

local function resolve_args(agent, opts)
    local args = {}
    if opts.variant then
        local v = (agent.variants or {})[opts.variant]
        if v then
            vim.list_extend(args, v)
        else
            vim.notify(("agents: %s has no '%s' variant"):format(agent.name, opts.variant),
                vim.log.levels.WARN)
        end
    end
    vim.list_extend(args, opts.args or {})
    return args
end

-- Flags only apply at spawn. Saying so beats silently ignoring them.
local function launch(agent, opts)
    opts = opts or {}
    local root = project_root()
    local key  = key_of(agent.name, root)
    local s    = sessions[key]

    if alive(s) then
        local want = build_argv(agent, resolve_args(agent, opts), opts.cmd)
        if not vim.deep_equal(want, s.argv) then
            vim.notify(('agents: %s already running in %s (flags ignored)')
                :format(agent.name, vim.fn.fnamemodify(root, ':t')), vim.log.levels.INFO)
        end
        return reveal(s)
    end

    sessions[key] = nil
    local spawned = spawn(agent, root, resolve_args(agent, opts), opts.env, opts.cmd)
    if spawned and opts.on_spawn then opts.on_spawn() end
    return spawned
end

local function agent_or_warn(name)
    local agent = M.agents[name]
    if not agent then
        vim.notify(("agents: no agent named '%s'"):format(tostring(name)), vim.log.levels.ERROR)
    end
    return agent
end

--- pager ----------------------------------------------------------------------

-- The top of an unmarked final reply: the first text below the last step (a tool call
-- or a thought) of the turn, or below your prompt when there was no step. Your prompt
-- is the second prompt marker from the end, the last one is the input box.
local function reply_line_after(lines, markers)
    local step, input
    for i = #lines, 1, -1 do
        if lines[i]:find(markers.prompt) then
            if input then
                -- without a step the prompt stays in view, as it can span several lines
                if not step then return i end
                for j = step + 1, input - 1 do
                    if lines[j]:find('^─') then break end
                    if lines[j]:find('%S') then return j end
                end
                return i
            end
            input = i
        elseif input and not step then
            for _, marker in ipairs(markers.steps) do
                if lines[i]:find(marker) then step = i end
            end
        end
    end
    return nil
end

-- The top of the final reply: the last reply marker below the line that echoes
-- your prompt, or that line when the turn wrote no reply. The input box carries the
-- prompt marker too, right under a rule, so a marker line under a rule is skipped.
-- Tool calls carry the reply marker as well, but they all come before the reply.
-- An agent that does not mark its replies gives the markers of what comes before one
-- instead, see reply_line_after().
local function reply_line(s)
    local markers = s.agent.markers
    local lines = vim.api.nvim_buf_get_lines(s.buf, 0, -1, false)
    if markers.steps then return reply_line_after(lines, markers) end
    local reply
    for i = #lines, 2, -1 do
        if lines[i]:find(markers.prompt) and not lines[i - 1]:find('^─') then
            return reply or i
        end
        if not reply and lines[i]:find(markers.reply) then reply = i end
    end
    return nil
end

-- Only a window that follows the output is pinned: one you are typing in, or one
-- whose cursor is on the last line. A window you scrolled back in stays put, and
-- so does one that already shows the top of the reply.
local function pin(s)
    if not alive(s) then return end
    local line = reply_line(s)
    if not line then return end
    local last = vim.api.nvim_buf_line_count(s.buf)
    local cur = vim.api.nvim_get_current_win()
    for _, win in ipairs(vim.fn.win_findbuf(s.buf)) do
        local typing = win == cur and vim.fn.mode() == 't'
        local fits = last - line < vim.api.nvim_win_get_height(win)
        local function show()
            if not vim.api.nvim_win_is_valid(win) then return end
            vim.api.nvim_win_call(win, function()
                vim.fn.winrestview({ topline = line, lnum = line, col = 0 })
            end)
        end
        local following = typing or vim.api.nvim_win_get_cursor(win)[1] == last
        if following and not fits then
            if typing then
                -- terminal mode keeps the cursor on the terminal's own, so the
                -- view can only move once stopinsert has taken effect
                vim.api.nvim_create_autocmd('ModeChanged', {
                    pattern = 't:*', once = true, callback = vim.schedule_wrap(show),
                })
                vim.cmd('stopinsert')
            else
                show()
            end
        end
    end
end

--- public api ---------------------------------------------------------------

M.project_root = project_root

-- The live session of an agent in a root, or nil.
function M.session(name, root)
    local s = sessions[key_of(name, root)]
    return alive(s) and s or nil
end

function M.list()
    local out = {}
    for _, name in ipairs(M.order) do
        for _, s in pairs(sessions) do
            if s.agent.name == name and alive(s) then table.insert(out, s) end
        end
    end
    return out
end

function M.hide(name)
    local s = sessions[key_of(name, project_root())]
    if alive(s) then hide_session(s) end
end

-- toggle closes when visible; focus never does, so the picker cannot close what
-- was just picked
function M.toggle(name, opts)
    local agent = agent_or_warn(name)
    if not agent then return end
    local s = sessions[key_of(agent.name, project_root())]
    if alive(s) and visible_win(s) then
        if opts and opts.warn_ignored then
            vim.notify(('agents: %s already running in %s (flags ignored)')
                :format(agent.name, vim.fn.fnamemodify(s.root, ':t')), vim.log.levels.INFO)
        end
        return hide_session(s)
    end
    return launch(agent, opts)
end

function M.focus(name, opts)
    local agent = agent_or_warn(name)
    if not agent then return end
    return launch(agent, opts)
end

function M.stop(name)
    local s = sessions[key_of(name, project_root())]
    if not alive(s) then
        vim.notify(('agents: %s is not running here'):format(name), vim.log.levels.WARN)
        return
    end
    pcall(vim.fn.jobstop, s.job)
end

function M.pick(opts)
    opts = opts or {}
    local root = project_root()
    local here, elsewhere, launchable = {}, {}, {}

    local function label(name, r, state)
        return ('%-10s %-18s %s'):format(name, vim.fn.fnamemodify(r, ':t'), state)
    end

    for _, s in ipairs(M.list()) do
        local item = {
            label = label(s.agent.name, s.root, visible_win(s) and '[visible]' or '[hidden]'),
            run   = function() reveal(s) end,
        }
        table.insert(s.root == root and here or elsewhere, item)
    end

    for _, name in ipairs(M.order) do
        if not alive(sessions[key_of(name, root)]) then
            table.insert(launchable, {
                label = label(name, root, '[launch]'),
                run   = function() (opts.launch or M.focus)(name) end,
            })
        end
    end

    local items = {}
    vim.list_extend(items, here)
    vim.list_extend(items, elsewhere)
    vim.list_extend(items, launchable)

    if #items == 0 then
        vim.notify('agents: no agents configured', vim.log.levels.WARN)
        return
    end
    if #items == 1 then return items[1].run() end

    vim.ui.select(items, {
        prompt = 'Agent:',
        format_item = function(i) return i.label end,
    }, function(choice) if choice then choice.run() end end)
end

-- Model pickers are per-agent: claude's --model/--append-system-prompt-file pair
-- and opencode's --model/--agent pair are not interchangeable, so each agent
-- carries its own model list and builds its own flags.
function M.pick_model(name, opts)
    opts = opts or {}
    local agent = agent_or_warn(name)
    if not agent then return end
    if not agent.models then
        vim.notify(('agents: %s has no model list configured'):format(agent.name),
            vim.log.levels.WARN)
        return
    end

    -- opts.goal reaches the list so a role can put it in its system prompt
    local items = agent.models(opts.goal)
    if #items == 0 then
        vim.notify(('agents: no models found for %s'):format(agent.name), vim.log.levels.WARN)
        return
    end

    -- argv list: paths and provider/model strings go through verbatim, escaping
    -- them would pass literal quotes to the agent. opts.args (family toggle
    -- flags) prepend the picker's own args so --continue/--verbose/--yolo apply
    -- to a model launch the same way they do to a bare one.
    local function go(item)
        local args = {}
        vim.list_extend(args, opts.args or {})
        vim.list_extend(args, item.args or {})
        -- a model can also carry env of its own, over the agent's, and a command
        -- that replaces the agent's
        M.focus(agent.name, { variant = opts.variant, args = args, env = item.env, cmd = item.cmd,
            on_spawn = opts.on_spawn })
    end

    if #items == 1 then return go(items[1]) end
    vim.ui.select(items, {
        prompt = agent.name .. ' model:',
        format_item = function(i) return i.label end,
    }, function(choice) if choice then go(choice) end end)
end

-- Called by lua/agent-saves.lua when an agent's Stop hook says a turn ended.
function M.turn_ended(name, root)
    local s = M.session(name, root)
    if not (M.config.pager and s and s.agent.markers) then return end
    vim.defer_fn(function() pin(s) end, PIN_DELAY_MS)
end

function M.toggle_pager()
    M.config.pager = not M.config.pager
    vim.notify(('agents: pager %s'):format(M.config.pager and 'on' or 'off'),
        vim.log.levels.INFO)
end

-- Called over RPC by scripts/remote-edit.lua, an agent's $VISUAL. The buffer is
-- wiped on close, which is what the script waits for.
function M.edit(file)
    vim.cmd('stopinsert')
    vim.cmd.tabedit(vim.fn.fnameescape(file))
    vim.bo.bufhidden = 'wipe'
end

-- A clean exit takes the window and buffer with it; a crash keeps the buffer so the
-- error stays readable, with nvim's own "[Process exited N]" at the bottom.
function M._on_exit(job, code)
    local s = by_job[job]
    if not s then return end
    by_job[job] = nil
    sessions[key_of(s.agent.name, s.root)] = nil

    vim.schedule(function()
        if code == 0 then
            for _, w in ipairs(vim.fn.win_findbuf(s.buf)) do
                if not is_last_window(w) then pcall(vim.api.nvim_win_close, w, true) end
            end
            pcall(vim.api.nvim_buf_delete, s.buf, { force = true })
        else
            vim.notify(('agents: %s exited with %d'):format(s.agent.name, code),
                vim.log.levels.WARN)
        end
    end)
end

--- setup --------------------------------------------------------------------

local function setup_autocmds()
    local group = vim.api.nvim_create_augroup('Agents', { clear = true })

    -- 'autoread' reloads files through a filesystem watcher; these checks are the
    -- fallback for changes it misses, e.g. on network drives
    if M.config.refresh.enable then
        vim.api.nvim_create_autocmd(
            { 'FocusGained', 'BufEnter', 'CursorHold', 'CursorHoldI', 'TermLeave' }, {
            group = group,
            callback = function(args)
                if vim.bo[args.buf].buftype == ''
                    and vim.fn.filereadable(vim.api.nvim_buf_get_name(args.buf)) == 1 then
                    vim.cmd('silent! checktime ' .. args.buf)
                end
            end,
        })
        if M.config.refresh.notify then
            vim.api.nvim_create_autocmd('FileChangedShellPost', {
                group = group,
                callback = function(args)
                    vim.notify(('agents: reloaded %s')
                        :format(vim.fn.fnamemodify(vim.api.nvim_buf_get_name(args.buf), ':t')),
                        vim.log.levels.INFO)
                end,
            })
        end
    end

    -- SIGTERM first, so an agent can persist its session and --continue still works
    vim.api.nvim_create_autocmd('VimLeavePre', {
        group = group,
        callback = function()
            for _, s in pairs(sessions) do pcall(vim.fn.jobstop, s.job) end
        end,
    })
end

-- Idempotent over the registry: re-sourcing this module keeps live sessions and
-- only resets the autocmds.
function M.setup(cfg)
    M.config = vim.tbl_deep_extend('force', vim.deepcopy(defaults), cfg or {})

    M.agents, M.order = {}, {}
    for _, a in ipairs(M.config.agents or {}) do
        if not a.name or not a.cmd then
            vim.notify('agents: every agent needs a name and a cmd', vim.log.levels.ERROR)
        else
            M.agents[a.name] = a
            table.insert(M.order, a.name)
        end
    end

    setup_autocmds()
    return M
end

return M
