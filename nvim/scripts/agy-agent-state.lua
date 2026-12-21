-- State reporter for antigravity, and edit gate for its tutor: `nvim --clean -l
-- agy-agent-state.lua <event>`, run by the hooks and the status line that
-- lua/plugins/agents.lua sets up for sessions started from nvim. A plain antigravity
-- session has only the stop hook, for the pager.
--
--   ready   status line. Reports 'working' while a turn runs and 'ready' when the
--           session takes input. agy's SessionStart hook runs only at the first
--           prompt, too late to say that a save can be sent, and an interrupted
--           turn ends without a Stop hook.
--   settled the same for a session started with a prompt, where being idle means
--           nothing until that prompt's turn has begun
--   busy    PreInvocation hook
--   stop    Stop hook, with the final reply, which agy leaves in its transcript
--   gate    PreToolUse hook: file edits outside tutorials/ always ask. Permission
--           rules cannot do this, agy lets edits inside the workspace through.

local event = _G.arg[1]
local ok, input = pcall(vim.json.decode, io.read('*a') or '', { luanil = { object = true } })
if not ok or type(input) ~= 'table' then input = {} end

local root = os.getenv('AGENT_ROOT')

-- agy reads a hook's stdout as JSON and logs an error when there is none. The
-- status line shows its stdout, so it gets nothing.
local function finish(result)
    if event ~= 'ready' and event ~= 'settled' then io.write(vim.json.encode(result or vim.empty_dict())) end
    os.exit(0)
end

if event == 'gate' then
    local path = vim.tbl_get(input, 'toolCall', 'args', 'Path')
    if root and type(path) == 'string' then
        if not vim.startswith(path, '/') then path = (input.cwd or root) .. '/' .. path end
        -- symlinks are resolved on the folder, since the file may not exist yet
        path = vim.fn.resolve(vim.fs.abspath(vim.fs.normalize(path)))
        path = vim.fn.resolve(vim.fs.dirname(path)) .. '/' .. vim.fs.basename(path)
        if vim.startswith(path, vim.fn.resolve(root) .. '/tutorials/') then finish() end
    end
    finish({ decision = 'force_ask', reason = 'the tutor may only write its plan under tutorials/' })
end

local server, name = os.getenv('NVIM'), os.getenv('AGENT_NAME')
if not (server and name and root) then finish() end

local report = event
if event == 'ready' or event == 'settled' then
    if input.agent_state == 'working' or input.agent_state == 'tool_use' then
        report = 'working'
    -- during sign-in and the trust prompt the state is something else
    elseif input.agent_state ~= 'idle' or (input.session_id or '') == '' then
        finish()
    end
end

-- a subagent finishing does not end the turn
if event == 'stop' and input.rootConversationId and input.conversationId ~= input.rootConversationId then
    finish()
end

local message
if event == 'stop' and input.terminationReason == 'NO_TOOL_CALL' and input.transcriptPath then
    local read, lines = pcall(vim.fn.readfile, input.transcriptPath, '', -20)
    for i = read and #lines or 0, 1, -1 do
        local parsed, step = pcall(vim.json.decode, lines[i], { luanil = { object = true } })
        if parsed and step.type == 'PLANNER_RESPONSE' and type(step.content) == 'string' then
            message = step.content
            break
        end
    end
end

pcall(function()
    local chan = vim.fn.sockconnect('pipe', server, { rpc = true })
    vim.rpcrequest(chan, 'nvim_exec_lua', 'require("agent-saves").on_state(...)',
        { name, root, report, message or vim.NIL })
end)
finish()
