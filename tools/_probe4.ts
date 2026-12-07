// Probe #4 — dump the exact wire shapes of the context/prompt payloads so the
// forge plugin writes schema-valid entries instead of guessing. Logs JSON for
// system[], messages[], and the prompt hook payload.
import fs from "node:fs"

const LOG = "C:\\Users\\Rayyan\\.config\\opencode\\.mahi-forge\\probe4.log"

function w(line: string) {
  try {
    fs.appendFileSync(LOG, line + "\n")
  } catch {}
}

function j(v: unknown, n = 3000): string {
  try {
    const s = JSON.stringify(v)
    return s === undefined ? String(v) : s.slice(0, n)
  } catch (e) {
    return "unstringifiable:" + String(e).slice(0, 80)
  }
}

export default {
  id: "mahi-probe4",
  setup: async (client: any) => {
    w("load")
    client.session.hook("context", (ctx: any) => {
      w("== context ==")
      w("system.len=" + (ctx?.system?.length ?? -1))
      w("system=" + j(ctx?.system, 6000))
      w("messages=" + j(ctx?.messages, 3000))
      w("model=" + j(ctx?.model, 500))
      w("agent=" + j(ctx?.agent, 500))
      w("options=" + j(ctx?.options, 800))
      w("tools=" + j(Object.keys(ctx?.tools ?? {}), 1200))
    })
    client.session.hook("prompt", (p: any) => {
      w("== prompt ==")
      w("prompt=" + j(p?.prompt, 2500))
      w("metadata=" + j(p?.metadata, 800))
      w("delivery=" + j(p?.delivery, 300))
    })
    client.session.hook("generate", (g: any) => {
      w("== generate ==")
      w("keys=" + Object.keys(g || {}).join(","))
      w("system.len=" + (g?.system?.length ?? -1))
      w("system0=" + j(g?.system?.[0], 1200))
    })
    client.session.hook("compaction", (c: any) => {
      w("== compaction ==")
      w("keys=" + Object.keys(c || {}).join(","))
    })
    return () => w("dispose")
  },
}
