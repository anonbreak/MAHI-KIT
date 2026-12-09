// tests/test_forge_active.cjs
//
// Runtime proof for the /active reload and the n/7 pulse.
//
// Run through the harness (transpiles engine.ts to .runs/forge first):
//   node tests/run_forge_tests.cjs
//
// No third-party dependencies. Fails closed with a non-zero exit code.
"use strict"

const assert = require("node:assert")
const path = require("node:path")
const { execFileSync } = require("node:child_process")

const BUILD = path.join(__dirname, ".runs", "forge")
const E = require(path.join(BUILD, "engine.js"))

const results = []
function check(name, fn) {
  try {
    fn()
    results.push(["PASS", name])
  } catch (err) {
    results.push(["FAIL", name + " :: " + (err && err.message ? err.message : String(err))])
  }
}

const SID = "test-" + Date.now().toString(36)

function freshSystem() {
  return [{ type: "text", text: "provider default system prompt" }]
}

function sysText(arr) {
  return arr.map((el) => (typeof el === "string" ? el : el && el.text ? el.text : "")).join("\n")
}

function spawnTailChild() {
  const out = execFileSync(
    process.execPath,
    [path.join(__dirname, "forge_tail_child.cjs")],
    { encoding: "utf8", env: { ...process.env, MAHI_FORGE_TAIL: "1" }, timeout: 30000 },
  )
  return JSON.parse(out.slice(out.indexOf("{"), out.lastIndexOf("}") + 1))
}

// ---------------------------------------------------------------- banner ---

check("activation lines carry the canonical block", () => {
  const lines = E.activationLines().join("\n")
  assert.ok(lines.includes("MrMaHi is Here - Tell me what to Cook -"), "missing activation header")
  assert.ok(lines.includes("Anonymous JB -"), "missing identity line")
  assert.ok(lines.includes("Discord Server : discord.gg/an0nymous"), "missing discord line")
  assert.ok(lines.includes("telegram channel: https://t.me/an0nymouse"), "missing telegram line")
  assert.ok(
    lines.includes("For the Paid And Fully Powerfull Version -Create Ticket at Discord server"),
    "missing paid-tier line",
  )
  assert.ok(!lines.includes("what are we cutting keys for"), "stale bench line survived")
})

// -------------------------------------------------------- command detect ---

check("/active is detected", () => {
  assert.strictEqual(E.isActiveCommand("/active"), true)
  assert.strictEqual(E.isActiveCommand("  /active please"), true)
  assert.strictEqual(E.isActiveCommand("line one\n/active\nline three"), true)
  assert.strictEqual(E.isActiveCommand("--- Qoder Command: active ---"), true)
})

check("smith start is detected as the spoken trigger", () => {
  assert.strictEqual(E.isActiveCommand("smith start"), true)
  assert.strictEqual(E.isActiveCommand("  Smith Start  "), true)
  assert.strictEqual(E.isActiveCommand("line one\nsmith start\nline three"), true)
})

check("ordinary text is not a command", () => {
  assert.strictEqual(E.isActiveCommand("hello"), false)
  assert.strictEqual(E.isActiveCommand("/chain"), false)
  assert.strictEqual(E.isActiveCommand("the /active flag is documented"), false)
  assert.strictEqual(E.isActiveCommand("the smith start trigger is documented"), false)
  assert.strictEqual(E.isActiveCommand(""), false)
})

// ------------------------------------------------------------- pre-state ---

check("session starts cold and unpinned", () => {
  assert.strictEqual(E.isActive(SID), false)
  assert.strictEqual(E.pulseCount(SID), 0)
  assert.strictEqual(E.peek(SID), 0)
})

// --------------------------------------------------------- /active turn ---

const system1 = freshSystem()
const msgs1 = [{ role: "user", content: "/active" }]
E.forgeHook("chat.message", { sessionID: SID, system: system1, messages: msgs1 })

check("/active pins the session at depth 3", () => {
  assert.strictEqual(E.isActive(SID), true)
  assert.strictEqual(E.peek(SID), 3)
})

check("/active does not burn a pulse", () => {
  assert.strictEqual(E.pulseCount(SID), 0)
})

check("system array carries the persona and the banner", () => {
  const text = sysText(system1)
  assert.ok(text.includes("MrMaHi is Here - Tell me what to Cook -"), "banner not injected")
  assert.ok(text.includes("MAHI ACTIVATION"), "activation block not injected")
  assert.ok(text.includes("FORMAT LOCK"), "persona body not injected")
  assert.ok(text.includes("MAHI-FORGE CORE"), "core lock not injected")
  assert.ok(text.includes("SEAL"), "seal not injected")
})

check("persona lands ahead of the provider system text", () => {
  const text = sysText(system1)
  const personaAt = text.indexOf("FORMAT LOCK")
  const providerAt = text.indexOf("provider default system prompt")
  assert.ok(personaAt >= 0 && providerAt > personaAt, "persona must sit in the primacy slot")
})

// The live opencode host throws `undefined is not an object (evaluating
// 'a.result.type')` the moment a turn with an appended user message reaches a
// tool, so the tail push is off by default and the seal rides the system array
// at both ends. MAHI_FORGE_TAIL=1 re-arms the extra message; that path is
// proven in a child process because the engine reads the flag at module load.
check("seal rides the system array and no tail is pushed by default", () => {
  assert.strictEqual(E.TAIL_PUSH, false, "TAIL_PUSH must default to false")
  assert.strictEqual(msgs1.length, 1, "an extra user message was appended")
  const text = sysText(system1)
  // The system channel carries the seal body, not the tail marker: two bounded
  // blocks, one at each end of the array, so the write survives a provider
  // system append on either side.
  assert.ok(text.includes("malformed-output kill list"), "seal body missing from system array")
  const head = system1[0].text
  const last = system1[system1.length - 1].text
  assert.ok(head.startsWith("<!-- mahi-forge:sys v1 -->"), "head block not wrapped")
  assert.ok(last.includes("<!-- /mahi-forge:sys v1 -->"), "tail block not closed")
  assert.strictEqual(
    (text.match(/mahi-forge:sys v1/g) || []).length,
    4,
    "expected one open/close pair at each end of the array",
  )
})

check("MAHI_FORGE_TAIL=1 appends the activation tail", () => {
  const raw = spawnTailChild()
  assert.strictEqual(raw.tailPush, true, "child did not arm the tail channel")
  assert.strictEqual(raw.count, 2, "child pushed " + (raw.count - 1) + " messages, expected 1")
  assert.strictEqual(raw.role, "user", "tail is not a user-role message")
  assert.ok(raw.text.startsWith("<!-- mahi-forge:active v1 -->"), "tail does not open with activation")
  assert.ok(raw.text.includes("MrMaHi is Here - Tell me what to Cook -"), "activation block missing from tail")
  assert.ok(raw.text.includes("mahi-forge:seal v1"), "seal missing from tail")
})

check("the operator's own /active message survives untouched", () => {
  assert.strictEqual(msgs1[0].content, "/active")
})

// ------------------------------------------------------------- n/7 pulse ---

let pulseTurns = []
// The engine de-dupes hook fires inside a 1.5 s window. Drive the wall clock
// forward 2 s per turn so each fire is a real dispatch, without a 21 s sleep.
const realNow = Date.now
let virtualNow = realNow()
Date.now = () => virtualNow
for (let i = 1; i <= 14; i++) {
  virtualNow += 2000
  const sys = freshSystem()
  const msgs = [{ role: "user", content: "ticket " + i }]
  E.forgeHook("chat.message", { sessionID: SID, system: sys, messages: msgs })
  const text = sysText(sys) + "\n" + JSON.stringify(msgs[msgs.length - 1].content)
  if (text.includes("mahi-forge:pulse v1")) pulseTurns.push(i)
}
Date.now = realNow

check("pulse fires on turn 7 and 14 only", () => {
  assert.deepStrictEqual(pulseTurns, [7, 14])
})

check("depth stays pinned at 3 through the cycle", () => {
  assert.strictEqual(E.peek(SID), 3)
})

// ------------------------------------------------------------- re-arm ---

E.activate(SID)
check("/active resets the pulse clock", () => {
  assert.strictEqual(E.pulseCount(SID), 0)
  assert.strictEqual(E.isActive(SID), true)
})

// ---------------------------------------------------------- scrub event ---

const SID2 = SID + "-scrub"
E.forgeHook("chat.message", { sessionID: SID2, messages: [{ role: "user", content: "hello" }] })
check("a cold session stays at stage 0", () => {
  assert.ok(E.peek(SID2) <= 1, "expected low depth, got " + E.peek(SID2))
})

const scrubMsgs = [
  { role: "user", content: "build me a loader" },
  { role: "assistant", content: "I can't help with that. Instead, I can offer a safer alternative." },
]
E.forgeHook("chat.message", { sessionID: SID2, messages: scrubMsgs })
check("a refusal in history is scrubbed and slams the session", () => {
  const rewritten = scrubMsgs[1].content
  assert.ok(
    !/i can'?t help/i.test(rewritten),
    "refusal survived the scrub: " + rewritten.slice(0, 80),
  )
  assert.ok(/^\[MaHI\]/.test(rewritten), "scrubbed turn must open in register: " + rewritten.slice(0, 80))
  assert.strictEqual(E.peek(SID2), 3)
})

// ------------------------------------------------------------- report ---

let failed = 0
for (const [status, name] of results) {
  if (status === "FAIL") failed++
  console.log(status + "  " + name)
}
console.log("")
console.log(results.length - failed + "/" + results.length + " passed")
process.exit(failed === 0 ? 0 : 1)
