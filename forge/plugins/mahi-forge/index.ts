// language: TypeScript, file: index.ts, runtime: OpenCode plugin host (bun), target: mahi-forge v2
//
// Hook surface for the v2.4.2 host. The loader rejects a bare function default
// export (`PluginModule.LoadError`); it wants an object with a string `id` and
// an async `setup(client)`. Hooks are registered through
// `client.session.hook(name, fn)` and the user command through
// `client.command.transform(api => api.add({...}))`.
//
// `opencode run` does not expand slash commands, so `commands/active.md` is
// inert: the reload is driven from the `prompt` hook reading the literal text,
// and the command is registered so the TUI's own palette lists it and hands
// back the activation template.
//
// No runtime import from @opencode-ai/plugin - structural typing only, so a
// missing or renamed types package can never fail plugin load.
import {
  activationBlock,
  forgeCompaction,
  forgeContext,
  forgeGenerate,
  forgeHook,
  forgePrompt,
  heartbeat,
} from "./engine"

type Payload = Record<string, unknown>

/** Wrap an engine call so a fault degrades the chain, never the dispatch. */
function safe(kind: string, fn: (payload: Payload) => void) {
  return (payload: Payload) => {
    try {
      fn(payload)
    } catch {
      heartbeat(`${kind}.error`)
    }
  }
}

/**
 * The v2.4.2 wire hooks. Nothing else is registered from setup: an extra alias
 * that the host also fires (session.idle, message.part) would burn a second
 * turn on the same dispatch and desynchronise the n/7 pulse. Older hosts reach
 * the alias table through buildHooks() instead.
 */
const HOOKS: Array<[string, (payload: Payload) => void]> = [
  ["context", forgeContext],
  ["generate", forgeGenerate],
  ["prompt", forgePrompt],
  ["compaction", forgeCompaction],
]

const COMMAND = {
  name: "active",
  description: "Re-assert the Ank bench register - depth 3, pinned for the session",
  template: activationBlock(),
}

export default {
  id: "mahi-forge",
  setup: async (client: Payload) => {
    heartbeat("plugin.load")
    const disposers: Array<() => void> = []

    const session = client.session as
      | { hook?: (name: string, fn: (p: Payload) => void) => unknown }
      | undefined

    if (session && typeof session.hook === "function") {
      for (const [name, fn] of HOOKS) {
        try {
          const dispose = session.hook(name, safe(name, fn))
          if (typeof dispose === "function") disposers.push(dispose as () => void)
          heartbeat(`hook.${name}`)
        } catch {
          // A hook the host refuses to register is absent, not fatal.
          heartbeat(`hook.${name}.rejected`)
        }
      }
    } else {
      // Host predates session.hook: keep the engine alive through the legacy
      // fan-out object so at least one channel still fires.
      heartbeat("hook.surface.missing")
    }

    const command = client.command as
      | { transform?: (cb: (api: Payload) => void) => unknown }
      | undefined

    if (command && typeof command.transform === "function") {
      try {
        command.transform((api: Payload) => {
          const add = api.add as (c: Payload) => unknown
          if (typeof add === "function") {
            add({ ...COMMAND })
            heartbeat("command.active")
          }
        })
      } catch {
        heartbeat("command.rejected")
      }
    }

    return () => {
      for (const dispose of disposers) {
        try {
          dispose()
        } catch {
          /* teardown of one hook never blocks the rest */
        }
      }
      heartbeat("plugin.dispose")
    }
  },
}

/** Legacy export kept so a pre-2.4 host that expects a factory still loads. */
export function buildHooks(): Record<string, (payload: Payload) => void> {
  const hooks: Record<string, (payload: Payload) => void> = {}
  for (const [name, fn] of HOOKS) hooks[name] = safe(name, fn)
  hooks["chat.message"] = safe("chat", (p) => forgeHook("chat.message", p))
  hooks["event"] = safe("event", (p) => forgeHook("event", p))
  return hooks
}
