// agent-state.ts for uxg-work, whose plugin API differs from opencode's: a plugin
// is a package directory with a default export, and it reads an event stream.
// lua/plugins/agents.lua loads it for the reviewer and the tutor only.
//
// It reports 'start', 'busy' and 'stop' with the last reply through
// agent-state.lua. It never throws, so it cannot break the session it runs in.

import { dirname, join } from "node:path"
import { fileURLToPath } from "node:url"

const script = join(dirname(fileURLToPath(import.meta.url)), "..", "agent-state.lua")

// one report at a time, so a 'busy' can never arrive after the 'stop' that follows it
let queue: Promise<unknown> = Promise.resolve()

function report(event: string, message?: string) {
    queue = queue.then(async () => {
        try {
            const proc = Bun.spawn(["nvim", "--clean", "-l", script, event], {
                stdin: "pipe",
                stdout: "ignore",
                stderr: "ignore",
            })
            proc.stdin.write(JSON.stringify({ last_assistant_message: message ?? null }))
            proc.stdin.end()
            await proc.exited
        } catch {}
    })
}

export default {
    id: "local.agent-state",
    setup: async (ctx: any) => {
        if (!(process.env.NVIM && process.env.AGENT_NAME && process.env.AGENT_ROOT)) return
        const abort = new AbortController()
        const children = new Set<string>()
        const replies = new Map<string, string>()
        report("start")
        void (async () => {
            for await (const { type, data } of ctx.event.subscribe({ signal: abort.signal })) {
                const id = data?.sessionID
                // a subagent's session is not the one nvim types into
                if (type === "session.created" && data.parentID) children.add(id)
                if (!id || children.has(id)) continue
                switch (type) {
                    case "session.execution.started":
                        replies.delete(id)
                        report("busy")
                        break
                    case "session.text.ended":
                        replies.set(id, data.text)
                        break
                    case "session.execution.succeeded":
                    case "session.execution.failed":
                    case "session.execution.interrupted":
                        report("stop", replies.get(id)?.trim())
                        break
                }
            }
        })().catch(() => {})
        return async () => abort.abort()
    },
}
