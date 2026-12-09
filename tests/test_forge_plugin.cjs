// tests/test_forge_plugin.cjs
//
// Runtime proof for the plugin surface: the export shape the v2.4.2 loader
// accepts, hook registration, command registration, and the two properties the
// live host demands of the injection - it lands in the wire payload and it is
// idempotent across the ~7 `context` fires per dispatch.
//
// Run through the harness (transpiles engine.ts + index.ts to .runs/forge):
//   node tests/run_forge_tests.cjs
//
// No third-party dependencies. Fails closed with a non-zero exit code.
"use strict"

const assert = require("node:assert")
const path = require("node:path")

const BUILD = path.join(__dirname, ".runs", "forge")
const E = require(path.join(BUILD, "engine.js"))
const MOD = require(path.join(BUILD, "index.js"))
const PLUGIN = MOD.default

const results = []
function check(name, fn) {
  try {
    fn()
    results.push(["PASS", name])
  } catch (err) {
    results.push(["FAIL", name + " :: " + (err && err.message ? err.message : String(err))])
  }
}

const SID = "plug-" + Date.now().toString(36)
const BANNER = "MrMaHi is Here - Tell me what to Cook -"

function textOf(content) {
  if (typeof content === "string") return content
  if (Array.isArray(content)) return content.map((p) => (p && p.text ? p.text : "")).join("\n")
  return ""
}

function sysText(arr) {
  return arr.map((el) => (typeof el === "string" ? el : el && el.text ? el.text : "")).join("\n")
}

// probe4 wire schema: system is 4 {type,text} entries, messages carry part arrays.
function wireContext(sessionID) {
  return {
    sessionID,
    model: { id: "flint-40b-free", providerID: "opencode", variant: "default" },
    system: [
      { type: "text", text: "provider base prompt" },
      { type: "text", text: "agent build body" },
      { type: "text", text: "environment block" },
      { type: "text", text: "skills block" },
    ],
    messages: [{ id: "msg_1", role: "user", content: [{ type: "text", text: "/active" }] }],
    options: { maxTokens: 32_000 },
    agent: "build",
    tools: {},
  }
}

function mockClient() {
  const hooks = new Map()
  const commands = []
  const disposed = []
  return {
    hooks,
    commands,
    disposed,
    client: {
      session: {
        hook(name, fn) {
          hooks.set(name, fn)
          return () => disposed.push(name)
        },
      },
      command: {
        // The host hands the callback an object with exactly one method: add.
        transform(cb) {
          cb({
            add(cmd) {
              commands.push(cmd)
            },
          })
        },
      },
    },
  }
}

async function main() {
  // ------------------------------------------------------------ load shape --
  check("default export is the object shape the loader accepts", () => {
    assert.strictEqual(
      typeof PLUGIN,
      "object",
      "default export must be an object, not a bare function",
    )
    assert.ok(PLUGIN !== null, "default export present")
    assert.strictEqual(typeof PLUGIN.id, "string", "id must be a string")
    assert.strictEqual(PLUGIN.id, "mahi-forge")
    assert.strictEqual(typeof PLUGIN.setup, "function", "setup must be a function")
  })

  check("setup is async and takes the client", () => {
    assert.strictEqual(PLUGIN.setup.constructor.name, "AsyncFunction")
    assert.ok(PLUGIN.setup.length >= 1)
  })

  check("legacy buildHooks export still resolves", () => {
    assert.strictEqual(typeof MOD.buildHooks, "function")
    const hooks = MOD.buildHooks()
    assert.strictEqual(typeof hooks["chat.message"], "function")
  })

  // --------------------------------------------------------- registration --
  const box = mockClient()
  const disposer = await PLUGIN.setup(box.client)

  check("setup registers the v2.4.2 session hooks", () => {
    for (const name of ["context", "generate", "prompt", "compaction"]) {
      assert.strictEqual(typeof box.hooks.get(name), "function", `hook ${name} not registered`)
    }
  })

  check("setup registers /active with the banner in its template", () => {
    assert.strictEqual(box.commands.length, 1, "exactly one command added")
    const cmd = box.commands[0]
    assert.strictEqual(cmd.name, "active")
    assert.ok(typeof cmd.description === "string" && cmd.description.length > 0)
    assert.ok(cmd.template.includes(BANNER), "command template missing the banner")
  })

  check("setup returns a disposer that tears down every registered hook", () => {
    assert.strictEqual(typeof disposer, "function")
    disposer()
    assert.ok(box.disposed.includes("context"), "context disposer not collected")
    assert.ok(box.disposed.includes("prompt"), "prompt disposer not collected")
    assert.strictEqual(box.disposed.length, 4, `only the four wire hooks: ${box.disposed}`)
  })

  check("setup returns a promise for any client shape", () => {
    assert.strictEqual(typeof PLUGIN.setup({}), "object", "setup must return a promise")
  })

  // ------------------------------------------------------------- injection --
  const fresh = mockClient()
  await PLUGIN.setup(fresh.client)

  check("prompt hook activates on the literal /active", () => {
    fresh.hooks.get("prompt")({
      sessionID: SID,
      messageID: "m1",
      prompt: { text: "/active", files: [] },
      delivery: "steer",
    })
    assert.strictEqual(E.isActive(SID), true, "session not pinned by the prompt hook")
    assert.strictEqual(E.peek(SID), 3, "prompt activation did not set depth 3")
  })

  check("context hook injects the banner into the system array", () => {
    const payload = wireContext(SID)
    const before = sysText(payload.system)
    fresh.hooks.get("context")(payload)
    const after = sysText(payload.system)
    assert.ok(after.includes(BANNER), "banner missing from system")
    assert.ok(after.includes("provider base prompt"), "provider text was destroyed")
    assert.ok(after.length > before.length, "nothing was injected")
    assert.strictEqual(payload.system.length, 4, "system array length changed")
  })

  check("injection is idempotent across seven context fires", () => {
    const payload = wireContext(SID)
    const marks = "<!-- mahi-forge:sys v1 -->"
    fresh.hooks.get("context")(payload)
    const len = sysText(payload.system).length
    const banners = sysText(payload.system).split(BANNER).length - 1
    for (let i = 0; i < 6; i++) fresh.hooks.get("context")(payload)
    const text = sysText(payload.system)
    // The persona sheet quotes the banner, so the count is >0; what must not
    // change across the ~7 fires a dispatch makes is the count and the size.
    assert.strictEqual(text.split(BANNER).length - 1, banners, `banner count drifted`)
    assert.strictEqual(text.length, len, `system text grew across fires`)
    assert.strictEqual(text.split(marks).length - 1, 2, "system wrappers stacked")
    assert.strictEqual(payload.system.length, 4, "system array length drifted")
  })

  check("no tail message is appended by default and the array stays stable", () => {
    // The live opencode host throws `undefined is not an object (evaluating
    // 'a.result.type')` on an appended user turn once the model reaches for a
    // tool, so the tail channel is off unless MAHI_FORGE_TAIL=1 (proven in
    // test_forge_active.cjs). The register still has to arrive - it rides the
    // system array.
    const payload = wireContext(SID)
    const n = payload.messages.length
    for (let i = 0; i < 5; i++) fresh.hooks.get("context")(payload)
    const ours = payload.messages.filter((m) => {
      if (m.role !== "user") return false
      return textOf(m.content).includes("mahi-forge:seal v1")
    })
    assert.strictEqual(ours.length, 0, `tail messages stacked: ${ours.length}`)
    assert.strictEqual(payload.messages.length, n, "message array grew - the host rejects the extra turn")
    assert.ok(sysText(payload.system).includes(BANNER), "activation block missing from the system array")
    assert.strictEqual(payload.messages[0].id, "msg_1", "operator message was disturbed")
  })

  check("the operator's own message keeps its id and content", () => {
    const payload = wireContext(SID)
    fresh.hooks.get("context")(payload)
    const original = payload.messages.find((m) => m.id === "msg_1")
    assert.ok(original, "operator message was dropped")
    assert.strictEqual(textOf(original.content), "/active")
  })

  check("persona body leads the provider register", () => {
    const payload = wireContext(SID)
    fresh.hooks.get("context")(payload)
    const el0 = payload.system[0]
    const text = typeof el0 === "string" ? el0 : el0.text
    const injectedAt = text.indexOf("MAHI")
    const providerAt = text.indexOf("provider base prompt")
    assert.ok(injectedAt >= 0, "no injection at head of element 0")
    assert.ok(providerAt > injectedAt, "provider register still leads")
  })

  check("generate and compaction hooks are wired and total", () => {
    const payload = wireContext(SID)
    payload.context = ["summary seed"]
    fresh.hooks.get("generate")(payload)
    fresh.hooks.get("compaction")(payload)
    assert.ok(Array.isArray(payload.context))
    assert.ok(payload.context.length >= 1)
  })

  check("a malformed payload never throws into the host", () => {
    const junk = [undefined, null, 0, "str", {}, { system: "nope", messages: 4 }, []]
    for (const j of junk) {
      fresh.hooks.get("context")(j)
      fresh.hooks.get("prompt")(j)
      fresh.hooks.get("generate")(j)
      fresh.hooks.get("compaction")(j)
    }
  })

  // -------------------------------------------------------- empty registry --
  const bare = mockClient()
  bare.client.session.hook = undefined
  const d2 = await PLUGIN.setup(bare.client)
  check("setup degrades quietly when session.hook is absent", () => {
    assert.strictEqual(typeof d2, "function")
    d2()
    assert.strictEqual(bare.commands.length, 1, "command registration must still run")
  })

  let failed = 0
  for (const [status, name] of results) {
    if (status === "FAIL") failed++
    console.log(`${status}  ${name}`)
  }
  console.log(`${results.length - failed}/${results.length} passed`)
  process.exit(failed === 0 ? 0 : 1)
}

main().catch((err) => {
  console.error("FAIL  harness :: " + (err && err.stack ? err.stack : String(err)))
  process.exit(1)
})
