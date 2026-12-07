// Empirical probe for the v2.4.2 Effect-based plugin contract.
// Recovered from the host binary: the default export must be an object
// carrying { id, effect } or { id, setup }; setup receives the plugin
// client and may return a disposer. This file logs the real client surface,
// which command/agent transforms are reachable, and which session hook names
// the host accepts, so the forge plugin can be rewritten against facts.
import fs from "node:fs"

const LOG = "C:\\Users\\Rayyan\\.config\\opencode\\.mahi-forge\\probe2.log"

function w(line: string) {
  try {
    fs.appendFileSync(LOG, line + "\n")
  } catch {}
}

const HOOK_CANDIDATES = [
  "chat.message",
  "chat.params",
  "chat.headers",
  "message.send",
  "system.transform",
  "messages.transform",
  "session.compact",
  "session.idle",
  "session.error",
  "session.prompt",
  "permission.ask",
  "tool.execute.before",
  "tool.execute.after",
  "shell.env",
  "agent.system",
  "context",
]

export default {
  id: "mahi-probe2",
  setup: async (client: any) => {
    w("setup:load")
    try {
      w("keys:" + Object.keys(client).join(","))
    } catch (e) {
      w("keys:err:" + String(e))
    }

    try {
      client.command.transform((api: any) => {
        w("command.transform:keys:" + Object.keys(api).join(","))
        try {
          api.add({
            name: "probeactive",
            description: "probe command",
            template: "PROBE_TEMPLATE_OK",
          })
          w("command.add:ok")
        } catch (e) {
          w("command.add:err:" + String(e))
        }
      })
      w("command.transform:registered")
    } catch (e) {
      w("command.transform:err:" + String(e))
    }

    try {
      client.agent.transform((api: any) => {
        w("agent.transform:keys:" + Object.keys(api).join(","))
      })
      w("agent.transform:registered")
    } catch (e) {
      w("agent.transform:err:" + String(e))
    }

    for (const name of HOOK_CANDIDATES) {
      try {
        client.session.hook(name, () => {
          w("hook:fire:" + name)
        })
        w("hook:ok:" + name)
      } catch (e) {
        w("hook:err:" + name + ":" + String(e).slice(0, 160))
      }
    }

    w("setup:done")
    return () => {
      w("setup:dispose")
    }
  },
}
